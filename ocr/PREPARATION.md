# Preparing a picture for Tesseract

Android (`dugcanlift-kit-android` `PhotoPreparation`) and the web
(`ocr/web/photo-text.js`) read pictures with Tesseract, which reads
white-on-dark text and small type badly. Both prepare each picture with this
one recipe, so a screenshot reads the same on a phone and in a browser.
iPhone's Vision gets the picture as it is and needs none of it.

The numbers are in `preparation.json`; the hand-worked vectors every build runs
are in `preparation-cases.json`. Change a number there and here together, and
in no build alone. Spec: LIFT superproject
`docs/superpowers/specs/2026-11-11-recipe-features-from-recime-design.md`,
call 2; plan `2026-11-12-recime-1-photo-import.md`, Task 1.

## The steps, in order

1. **Upright.** The picture is turned as its EXIF orientation says before
   anything else (Android `ImageDecoder`, or `ExifInterface` on API 26-27; web
   `createImageBitmap(file, { imageOrientation: 'from-image' })`).
2. **Gray.** Each pixel becomes `round(0.299 R + 0.587 G + 0.114 B)`
   (Rec. 601 luma, `lumaWeights`), rounded half up. Alpha is ignored.
3. **Invert when dark.** When the mean gray of the whole picture is below
   127.5 (`invertBelowMean`), every pixel becomes `255 − gray`. Tesseract is
   trained on dark text on a light page; a dark-mode screenshot is the
   opposite. A mean of exactly 127.5 is not inverted.
4. **Scale.** The picture is **tall** when its height is more than 2.5 times
   its width (`stripAspect`). Start at scale 1. If the short side is below
   1200 px (`minShortSidePx`), scale up so it is 1200. Then:
   - not tall: if the long side would pass 3000 px (`maxLongSidePx`), scale so
     it is 3000. When both rules cannot hold, this cap wins.
   - tall: if the width would pass 3000 px, scale so it is 3000. The height is
     not capped; step 6 cuts it instead, so a long scrolling screenshot keeps
     text large enough to read.

   The new size is each side times the scale, rounded half up. Scaling is
   bilinear. (Bilinear is the one step whose pixels may differ slightly
   between builds; the vectors pin sizes, not scaled pixels.)
5. **Stretch.** Sort the gray values; with `n` of them, `lo` is the value at
   index `floor((n − 1) × 1 / 100)` and `hi` the value at
   `ceil((n − 1) × 99 / 100)` (`stretchLowPercentile`,
   `stretchHighPercentile`), both worked in integers. Each pixel becomes
   `round((v − lo) × 255 / (hi − lo))`, clamped to 0-255. When `hi == lo` the
   picture is left as it is.
6. **Strips.** A picture that is not tall is one strip. A tall one is cut
   into horizontal strips 3000 px high overlapping by 100 px
   (`stripOverlapPx`): strip `k` runs from `k × 2900` to
   `min(k × 2900 + 3000, height)`, and the last is the one that reaches the
   bottom. Each strip is read on its own and `PhotoRecipeText.joinStrips`
   puts them back together, keeping once a line read on both sides of a seam.

## Why these numbers

- **1200 px short side.** Phone screenshots are about 1170 px wide; text in a
  caption is 30-40 px high at that size, which Tesseract's LSTM reads well. A
  smaller picture is scaled up to the same.
- **3000 px cap.** Past it, a camera photo's text is far larger than it needs
  to be and the read is slower for nothing.
- **2.5 : 1 and strips.** A scrolling screenshot 1170 × 6000 capped at
  3000 px tall would be 585 px wide, with text too small to read. Reading it
  in strips keeps the width.
- **1st and 99th percentiles.** A stretch on the true minimum and maximum
  does nothing when one black and one white pixel exist, which they nearly
  always do (a status bar, a logo).
