#!/usr/bin/env python3
"""Consent-aware local Whisper fine-tuning for SkillType."""
import argparse
import hashlib
import json
import math
import re
import unicodedata
import wave
from pathlib import Path

SPLITS = ("train", "validation", "test")

def manifest(path):
    root = path.resolve().parent
    rows = {key: [] for key in SPLITS}
    speakers, audio = {}, {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        row = json.loads(line)
        if row.get("permission") not in {"consented", "licensed"}:
            raise ValueError(f"Row {number}: verify and record permission for training/evaluation.")
        if not isinstance(row.get("transcript"), str) or not row["transcript"].strip():
            raise ValueError(f"Row {number}: a nonempty human-checked transcript is required.")
        split, speaker = row.get("split"), row.get("speaker")
        if split not in rows or not isinstance(speaker, str) or not speaker.strip():
            raise ValueError(f"Row {number}: invalid split or missing pseudonymous speaker ID.")
        if speakers.setdefault(speaker, split) != split:
            raise ValueError(f"Row {number}: speaker overlaps another split.")
        wav = (root / row["audio"]).resolve()
        if not wav.is_relative_to(root):
            raise ValueError(f"Row {number}: audio must stay in the chosen dataset directory.")
        if wav.stat().st_size > 1_000_000:
            raise ValueError(f"Row {number}: oversized clip.")
        with wave.open(str(wav), "rb") as clip:
            if (clip.getframerate(), clip.getnchannels(), clip.getsampwidth()) != (16000, 1, 2):
                raise ValueError(f"Row {number}: expected 16 kHz mono PCM16 WAV.")
            if not 0.25 <= clip.getnframes() / 16000 <= 29.5:
                raise ValueError(f"Row {number}: duration must be 0.25–29.5 seconds.")
            fingerprint = hashlib.sha256(clip.readframes(clip.getnframes())).digest()
        if fingerprint in audio:
            raise ValueError(f"Row {number}: duplicate audio in dataset.")
        audio[fingerprint] = split
        rows[split].append((wav, row["transcript"].strip()))
    if any(not rows[key] for key in SPLITS):
        raise ValueError("Provide independent train, validation, and test splits.")
    return rows

def tokens(text):
    text = unicodedata.normalize("NFKC", text).casefold()
    return "".join(" " if unicodedata.category(c).startswith("P") else c for c in text).split()

def word_errors(reference, prediction):
    prev = list(range(len(prediction) + 1))
    for i, a in enumerate(reference, 1):
        current = [i]
        for j, b in enumerate(prediction, 1):
            current.append(min(prev[j]+1, current[j-1]+1, prev[j-1]+(a != b)))
        prev = current
    return prev[-1]

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("manifest", type=Path)
    p.add_argument("--validate-only", action="store_true")
    p.add_argument("--base-model", type=Path, help="Local Hugging Face-format Whisper checkpoint")
    p.add_argument("--output", type=Path, help="New path outside the Git checkout")
    p.add_argument("--language", default="hi")
    p.add_argument("--steps", type=int, default=200)
    args = p.parse_args()
    rows = manifest(args.manifest)
    print(json.dumps({key: len(value) for key, value in rows.items()}), flush=True)
    if args.validate_only:
        return
    if not args.base_model or not args.base_model.is_dir() or not args.output or args.output.exists():
        p.error("Training needs an existing local --base-model and a new --output directory.")
    if args.steps < 1:
        p.error("--steps must be positive")
    import numpy as np
    import torch
    from transformers import Seq2SeqTrainer, Seq2SeqTrainingArguments, WhisperForConditionalGeneration, WhisperProcessor

    processor = WhisperProcessor.from_pretrained(str(args.base_model), local_files_only=True, language=args.language, task="transcribe")
    model = WhisperForConditionalGeneration.from_pretrained(str(args.base_model), local_files_only=True, use_safetensors=True)
    model.generation_config.language = args.language
    model.generation_config.task = "transcribe"
    model.generation_config.forced_decoder_ids = None
    model.config.use_cache = False

    class Dataset(torch.utils.data.Dataset):
        def __init__(self, items): self.items = items
        def __len__(self): return len(self.items)
        def __getitem__(self, index):
            path, transcript = self.items[index]
            with wave.open(str(path), "rb") as wav:
                audio = np.frombuffer(wav.readframes(wav.getnframes()), dtype="<i2").astype(np.float32) / 32768
            labels = processor.tokenizer(transcript).input_ids
            if len(labels) > model.config.max_target_positions:
                raise ValueError("Transcript is too long for the model. Split that clip and its transcript.")
            return {"input_features": processor.feature_extractor(audio, sampling_rate=16000).input_features[0],
                    "labels": labels}

    def collate(samples):
        batch = processor.feature_extractor.pad([{"input_features": s["input_features"]} for s in samples], return_tensors="pt")
        labels = processor.tokenizer.pad([{"input_ids": s["labels"]} for s in samples], return_tensors="pt")
        ids = labels.input_ids.masked_fill(labels.attention_mask.ne(1), -100)
        if ids.size(1) and (ids[:, 0] == model.config.decoder_start_token_id).all():
            ids = ids[:, 1:]
        batch["labels"] = ids
        return dict(batch)

    def metrics(result):
        labels = np.where(result.label_ids == -100, processor.tokenizer.pad_token_id, result.label_ids)
        reference = processor.tokenizer.batch_decode(labels, skip_special_tokens=True)
        prediction = processor.tokenizer.batch_decode(result.predictions, skip_special_tokens=True)
        pairs = [(tokens(a), tokens(b)) for a, b in zip(reference, prediction)]
        total = sum(len(a) for a,b in pairs)
        return {"wer": sum(word_errors(a,b) for a,b in pairs) / total if total else 0.0}

    config = Seq2SeqTrainingArguments(output_dir=str(args.output), max_steps=args.steps,
        per_device_train_batch_size=1, per_device_eval_batch_size=1, gradient_accumulation_steps=8,
        learning_rate=1e-5, gradient_checkpointing=True, predict_with_generate=True, generation_max_length=225,
        eval_strategy="steps", eval_steps=max(1,args.steps//4), save_strategy="steps", save_steps=max(1,args.steps//4),
        save_total_limit=2, report_to="none", logging_steps=max(1,args.steps//10), dataloader_pin_memory=False,
        remove_unused_columns=False, load_best_model_at_end=True, metric_for_best_model="wer", greater_is_better=False)
    trainer = Seq2SeqTrainer(model=model,args=config,train_dataset=Dataset(rows["train"]),
        eval_dataset=Dataset(rows["validation"]),processing_class=processor,
        data_collator=collate,compute_metrics=metrics)
    print(json.dumps({"baseline":trainer.evaluate(metric_key_prefix="baseline")}), flush=True)
    trainer.train()
    print(json.dumps({"tuned":trainer.evaluate(metric_key_prefix="tuned")}), flush=True)
    trainer.save_model(str(args.output / "checkpoint"))
    processor.save_pretrained(str(args.output / "checkpoint"))
    # The separate test split stays untouched until a checkpoint is chosen.
if __name__ == "__main__":
    main()
