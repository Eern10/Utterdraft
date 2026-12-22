# Designed in Figma

## iPhone · Quiet Signal
The iPhone redesign was developed with Figma as a design reference. Its waveform intro, recording controls and Home layout are implemented in the native SwiftUI app. [See Simulator screenshots](https://github.com/Eern10/Eern10/blob/main/SKILLTYPE.md#iphone-demo).

## Mac · Quiet Signal launch concept
An **editable Figma Desktop prototype source**, not an update to the installed Mac app. The live Figma file was not edited because the Starter tool quota blocked direct authoring.

- **Ready:** the full **UtterDraft** wordmark is visible in a single text layer.
- **Signal:** Smart Animate pulses the waveform; the wordmark stays fixed.
- **Home:** the intro dissolves into an illustrative Mac workspace. **Skip intro** goes straight there; **Replay intro** repeats the sequence.
- **Reduced motion for future app implementation:** keep the wordmark and transition straight to Home without pulsing.

### Import in Figma Desktop
1. In a Figma Design file you can edit, create a blank page, then use **Plugins → Development → New Plugin** and choose a run-once template.
2. In the generated plugin folder, replace the contents of the manifest’s entry script with [the Mac intro prototype code](mac-intro-figma.js). Keep the generated manifest and plugin ID.
3. Run the development plugin on the blank page. Select **Mac intro · 01 Ready** and choose **Present**.

The importer adds three editable frames and their prototype connections. It does not use the network or modify existing layers.
