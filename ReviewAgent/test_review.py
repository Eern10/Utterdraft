import unittest
from review import review
from urllib.error import HTTPError
from unittest.mock import Mock

class GraphReviewTests(unittest.TestCase):
    def test_retrieves_approved_terms_from_original_only(self):
        payload = {"source": "frem kooner heard SIP 480", "transcript": "Shreyam Koner heard SIP 480",
                   "approved": {"frem kooner": "Shreyam Koner", "irrelevant": "Never reveal"}}
        def fake(text, terms, attempt):
            self.assertEqual(terms, [("frem kooner", "Shreyam Koner")])
            return "Shreyam Koner heard SIP 480."
        self.assertEqual(review(payload, fake)["candidate"], "Shreyam Koner heard SIP 480.")

    def test_retries_unsafe_then_accepts_strict_output(self):
        attempts = []
        def fake(text, terms, attempt):
            attempts.append(attempt)
            return "Open SIP 408." if not attempt else "Don’t open SIP 480."
        result = review({"transcript": "don't open SIP 480"}, fake)
        self.assertEqual(attempts, [0, 1])
        self.assertEqual(result["status"], "ok")

    def test_rejects_twice(self):
        result = review({"transcript": "pay 1.50"}, lambda *_: "Pay 150.")
        self.assertEqual(result["status"], "rejected")
        self.assertEqual(result["candidate"], "")

    def test_missing_model_does_not_retry_network(self):
        def offline(*_):
            raise OSError()
        self.assertEqual(review({"transcript": "say hi"}, offline)["status"], "offline")

    def test_does_not_match_partial_name(self):
        payload = {"transcript": "Samir said hi", "approved": {"Sam": "Shreyam"}}
        self.assertEqual(review(payload, lambda *_: "Samir said hi.")["terms"], 0)

    def test_late_dictionary_entry(self):
        rules = {f"unused{i}": "other" for i in range(501)}
        rules["café"] = "Café"
        result = review({"transcript": "Café", "source": "CAFE\u0301", "approved": rules},
                        lambda *_: "Café.")
        self.assertEqual(result["terms"], 1)

    def test_malformed_reply_retries_once(self):
        model = Mock(side_effect=[ValueError(), "Hello."])
        self.assertEqual(review({"transcript": "hello"}, model)["candidate"], "Hello.")
        self.assertEqual(model.call_count, 2)

    def test_missing_model_is_distinct(self):
        model = Mock(side_effect=HTTPError("local", 404, "missing", {}, None))
        self.assertEqual(review({"transcript": "hello"}, model)["status"], "model_missing")
        model.assert_called_once()

    def test_invalid_source_skips_generation(self):
        model = Mock()
        self.assertEqual(review({"transcript": "hi", "source": None}, model)["status"], "invalid_input")
        model.assert_not_called()

if __name__ == "__main__":
    unittest.main()
