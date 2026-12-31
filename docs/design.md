# Design notes

The look is Android's Material You. Every colour, size, shape and text style is
in `lib/ui/theme.dart`.

- **The bloom means done.** A circle opens into six petals when a habit is done.
  Only the headline number and the app icon share that shape.
- **Colour is never the only clue.** Every kind of day has its own shape:

  | Day | Shape |
  | --- | --- |
  | Done, or within a limit | Bloom |
  | Partly done | Part of a ring |
  | Missed | Small open dot |
  | Logged towards a week, a month or no goal | Small filled dot |
  | Done on a rest day | Outline of a bloom |
  | Skipped or paused | Striped circle |
  | Over a limit, or a slip | Orange square |
  | A limit with nothing logged | Question mark |
  | Rest day, or before the habit began | Plain number |

- **Today is never shown as missed**, because it is not over.
- **Things move only in answer to a touch**, and not at all when the phone asks
  for less motion.

## The font

`assets/fonts/GoogleSansFlex.ttf` is cut down from the
[full font](https://github.com/google/fonts/tree/main/ofl/googlesansflex), from
3.9 MB to under 300 KB, by keeping only the axes the app uses:

```sh
fonttools varLib.instancer "GoogleSansFlex[ROND,opsz,slnt,wdth,wght].ttf" \
  wght=400:700 ROND=0:100 wdth=100 slnt=0 opsz=18 -o GoogleSansFlex.ttf
```

## The pictures

`docs/screens` is drawn by the app itself:
`flutter test tool/screens_test.dart --update-goldens`.
