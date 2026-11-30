# Guide examples

Every craft word in the [vocabulary](craft-vocabulary.md) has one example in the Guide, drawn by Taste. Nothing is copied from another product. Other people's work is linked from a word's source, never pictured. The one exception is Hokusai's *Under the Wave off Kanagawa* (The Great Wave), which is in the public domain. Five examples use it: Visual weight, Framing, Crop, Color grade and Aspect ratio. The bundled copy is 720 px wide, made from the [Art Institute of Chicago's public-domain image](https://www.artic.edu/artworks/24645).

The examples live in `app/Resources/ui/guide/`:

- `examples.json` holds one entry per Example ID from the vocabulary's last column.
- `examples.css` holds the small kit every example draws with, then each example's own rules on one line.
- `examples.js` draws the examples and makes them playable.
- `great-wave.jpg` is the bundled picture.

## One entry

Each example is drawn in a box of 360 by 200 units and scaled to fit its tile or its page.

| Key | What it holds |
| --- | --- |
| `h` | The drawing's markup, placed inside `<div class="d d-<id>">`. Any shape in it carries its own `fill`. |
| `o` | Labels of its versions. The drawing's `data-s` is the version's index, and the kit hides `.s0`, `.s1` and `.s2` outside their version. |
| `oi` | The version shown first. Without it the last one shows, which is the better one where there is a weaker and a better version. |
| `v` | One slider: `[property, min, max, step, start, cssUnit, label, shownUnit]`. The slider writes the custom property on the drawing. A shown unit of `cr` shows the contrast ratio instead of the value. |
| `p` | A Play button: `[mode, label]`. Mode 1 switches the class `go` on and off; mode 2 plays it again from the start. |
| `n` | The caption under the example. |
| `snd` | The notes Play sounds, one list per version or one for all. Each note is `[type, frequency, start, attack, decay, gain]`, with times in seconds. Type 0 to 3 is a sine, triangle, square or sawtooth wave; above 3 is noise filtered below the frequency. |

Inside a drawing, an element with `data-t` switches `go` when pressed, `data-on` and `data-off` set it, and `data-st` picks a version. An element with class `dg` can be dragged, or moved with the arrow keys, within `data-b="minX,maxX,minY,maxY"`. It writes `--dx` and `--dy` on the drawing.

## Using them on a page

The page links `guide/examples.css` and loads `guide/examples.js` before its own script. That script defines `window.TasteExamples`:

- `load()` reads the examples once and resolves with them. It resolves with an empty set if they cannot be read.
- `has(id)` says whether an Example ID has a drawing.
- `tile(id)` gives the markup for a small, inert drawing.
- `figure(id)` gives the large drawing with its version buttons, Play button or slider, its caption, and the line that says Reduce Motion is on. The word's title and meaning are the page's own.
- `mount(root)` wires the version buttons, Play and slider of every figure inside `root`, including figures added later. It draws nothing: the page calls `fit(root)` after each render. It returns a function that stops it.
- `fit(root)` draws the examples in `root` that are new since the last call. The page calls it after each render. A drawn example keeps its scale by itself, including a tile that a search hides and shows again.
- `reducedMotion` is true while the Mac's Reduce Motion setting is on.

Each drawing sits in its own shadow root, so the page's styles cannot change it. The Workshop colors and faces still reach it, because they are custom properties on the page. Sound and motion start only on a press. With Reduce Motion on, a played example lands on its end at once.
