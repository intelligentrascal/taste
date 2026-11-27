# Trial before app code

**Run: 2026-11-27.** This was a manual trial of public examples, not an app prototype. It tested whether a dated still represented a scrolled page, whether a short share could be read on another computer, and whether remembered details separated similar references. It did not use the private collection or the starter screenshots.

## Capture: a dated still is useful, not necessarily complete

In an isolated browser at 1280 × 800, open the public source and take a visible-screen picture and an attempted whole-page still. Scroll through the actual page. Compare a deeper live section with the still; for changing content, compare two live positions and capture the full page again after visiting them.

| Source | What the still showed | What live scrolling added |
| --- | --- | --- |
| [Clay](https://www.clay.com/) | A 1280 × 8000 still included the hero, testimonials and illustrated feature sections, then cut off in the resources section. | The live page reached a footer that was absent from the still. The funnel and moving colored balls also appeared at different positions across hero shots; no still holds their timing. |
| [Dia](https://www.diabrowser.com/) | An initial 1280 × 6175 still showed the hero and some text, but large regions below were blank. | The first two scrolls showed the Friday Brief and the blue weekly recap with different active chapters. A second full-page still at 1280 × 6458 recovered the chapter images, work examples and footer, but did not preserve the scroll progression. |
| [Safari](https://www.apple.com/safari/) | A 1280 × 8000 still included privacy and some performance content, ending partway through the page. | Live scrolling reached the Extensions and Tab Groups cards, which the still omitted. |

Store the source and first-screen still promptly. Mark below-fold gaps or truncation as incomplete; do not call a tall file a whole-page capture unless it was checked past the first screen. Keep a later capture separate from the first one. The Dia states show why a short scroll recording can add evidence; this run compared states, not continuous timing. The first app still needs to verify the save shortcut and after-fold capture in Arc, Chrome, Brave and Firefox. The isolated browser trial does not stand in for those four checks.

## Share: the recipient got the detail; the packaging exposed two gaps

Give a reader short pasteable text with the source, the part and an attributed note, plus a single copy of the chosen image. Do not send the other captures or any library context. Ask the reader to open the picture, locate the part, and restate the note. Compare the copy's digest with the original.

Both the local reader and an independent reader on a second computer identified the Clay homepage, the funnel and magnifying glass above the main headline, and the trial observer's suggestion to study the visual metaphor rather than copy the artwork. The second reader received only the note and one 1280 × 800 picture. The picture's SHA-256 matched. No other saves were part of the rehearsal; this does not verify enforcement by a real library.

Two packaging problems surfaced:

1. The text scoped the design ask to one part, but the picture also showed the rest of the first screen. Scope and visible bounds are separate: use an explicit contextual still, or preview and send a crop when only that part should be visible.
2. The transfer added a digest prefix to the filenames, so the text no longer pointed to the actual filename. Validate the delivered name or use a stable identifier that travels with the copy.

The remote reader also reported a shell status line at the end of its read. The local note contains no such line; the reported remote size matches the local byte count. The line was not verified to be part of the transferred file.

## Search: return the evidence and admit ambiguity

Use short public descriptions of Clay and Dia, with Safari as a deliberately similar browser result. Search for the remembered feature without typing a title. Identify the matching detail as well as the result. When both browser sites fit, don't force a winner. This compares plain description search with meaning-based retrieval, not a trained or blinded benchmark.

| Remembered detail | Expected | Offline phrase search | Claude |
| --- | --- | --- | --- |
| Funnel and magnifying glass | Clay | Clay | Clay |
| Blue weekly recap | Dia | Dia | Dia |
| Browser privacy comparison | Safari | Safari | Safari |
| Warm browser site where work becomes a digest as I move down | Dia | No match | Dia, citing the golden hero, brief and scroll chapters |
| Browser showing the product in use | Ambiguous: Dia or Safari | Safari only | Ambiguous: Dia or Safari, with evidence for each |

The exact-phrase baseline used case-insensitive AND matching with filler stripped and no synonym expansion. It matched three of five expected outcomes. One separately approved Claude request matched all five. Its user prompt was 1,068 bytes, plus a short system instruction. It contained only descriptions, public URLs and these cues; there were no image uploads or tool requests. The call took 4.82 seconds wall-clock (3.995 seconds reported API time). The runner reported 2 input tokens plus 974 cache-creation input tokens, 824 output tokens and a $0.000607 cost estimate. That estimate and the token counts are not a reading of the plan's remaining allowance. No account balance was read.

Keep original saving and plain search independent of Claude. A broad query should show what matched and let the captain decide, rather than silently offering the nearest-looking result as fact. One public trial does not establish retrieval quality, latency or allowance use on the private collection or at realistic scale.

See the [approved vision](../STRATEGY.md#vision), [sharing decision](adr/0001-selected-only-access.md) and [on-demand vocabulary](craft-vocabulary.md).
