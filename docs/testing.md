# Checking Taste

## Core tests

`./scripts/test.sh` runs the TasteCore tests with the Command Line Tools' Testing framework. Each suite names the agreed rule it guards:

- **Saving:** the original is kept byte for byte, a bare name is not guessed, a skill link keeps its source, path and ref, a video link keeps its moment, and paths outside a reference are refused.
- **Manual clipboard input:** split a paste only when each nonblank line is a link; otherwise persist the verbatim text as an inert original. Search finds that reference by words in the original.
- **Capture verdicts:** a page is complete only when the capture reached its bottom, and a page past 16,000 px says where it ended.
- **Sharing:** only the chosen reference is shared, copies need permission and match the original, and notes stay out unless included.
- **Labels:** only craft-vocabulary words survive, removed words stay out, and a reference kept off Claude is never sent.
- **Guide:** each word page shows the meaning, cue, effect, source link, other names and related words from the vocabulary, with markdown emphasis removed and each area's lens.
- **Vocabulary:** all 136 words across 15 areas have a meaning, cue, source, effect and distinct example ID; related words resolve, and the labeller reads every word under its area.
- **Guide examples:** every example ID in the vocabulary has one drawn example. The plan's counts of versions, sliders and Play buttons hold, and the right twelve words make a sound. Only Affordance and Direct manipulation can be dragged, and five examples use the bundled Great Wave.
- **Backup:** a restore gives back the same original, and a damaged export restores nothing.
- **Filter pills:** two kinds show both kinds, a craft label or detail narrows them, and only pills some reference carries are offered.
- **Live cards:** a saved clip plays in its card, a moving GIF or SVG is told from a still picture, a website with no recording shows its still and does not claim to move, and code shows its opening lines. The test files are in `app/Tests/Fixtures`.

## Browser add-on in throwaway profiles

`e2e/addon-check.mjs` opens a real browser with a new empty profile and loads the add-on. It saves a public page and reads the result back from a running Taste. It never opens your own browser profiles.

```sh
cd e2e && npm install && cd ..
TASTE_HOME=/path/to/empty/folder TASTE_DEV=1 build/Taste.app/Contents/MacOS/Taste &
node e2e/addon-check.mjs chrome https://www.diabrowser.com/ /path/to/scratch
node e2e/addon-check.mjs brave https://www.diabrowser.com/ /path/to/scratch
node e2e/addon-check.mjs firefox https://www.diabrowser.com/ /path/to/scratch
```

A browser grants the add-on's activeTab permission only for a real key press or click. The check builds the package for that browser and gives the copy access to every site. In Chromium it invokes the installed worker’s save handler for the loaded test page. In Firefox the copy starts a save when the page ending in `#taste-check` loads. Both run the add-on’s own saving code. The check passes when Taste names the right browser, keeps a complete visible screen, and keeps a whole page that is complete or marked incomplete.

Arc cannot be driven this way, so it is checked by hand below.

## Navigation, capture and package regression checks

With the disposable Taste app above running in check mode, and `TASTE_CLAUDE=e2e/fixtures/claude-stand-in.sh` so an explicit label request returns Kerning and Easing without asking Claude, run:

```sh
node --test e2e/navigation-check.mjs e2e/capture-check.mjs e2e/addon-package-check.mjs e2e/guide-check.mjs e2e/examples-check.mjs
```

The navigation check clicks through the real Taste interface. The capture check reads painted pixels from a reduced copy of Clay’s consent layout without contacting the site. The guide check opens the Guide from the top bar, searches, browses by lens and A to Z, opens a word with Enter and returns with Escape, and lays the page out at 390 px. It also saves a picture, follows its craft label to the word's page, opens the save from that page and removes a label. The package check loads the add-on in Chromium and reads the background entry from its running service worker.

The examples check first opens the Guide from the top bar. It checks that a tile is painted, and that a word page's slider changes its drawing. It also checks that the Guide falls back to plain words when the examples' stylesheet is missing. The rest of the check uses a harness on the same page: a 360 px stage beside the hidden Guide, under the page's own content rules. There, one drawn unit is one pixel, and every example is shown in turn.

On the stage, the check confirms these:

- Every example draws in every version.
- Each version button and Play button changes what is drawn or played. Each slider is moved to its ends and its middle: the drawing changes at one or more of those positions, and the value shown matches each one.
- Choosing another version puts a played example straight back at rest, without moving.
- Sound starts only on Play.
- The two draggable examples follow the pointer and the arrow keys, and let go when the pointer is lost.
- With reduced motion, the first frame after Play is already the end pose, no Play example runs an animation, and a line says so.
- Must finish first keeps moving when pressed again, and Undo moves focus and makes the deleted row unreachable at once.
- Whole print shows the whole picture once, and a framed example shows its whole drawing inside the frame.
- The Great Wave loads from the app, and a tile is scaled to its width.

It takes about a minute and a half. It runs in Chrome, so it cannot hear sound or prove the Mac app's own web view. Person check 6 covers both.

## Checks that need a person

1. **The real shortcut.** In Arc, Chrome, Brave and Firefox, install the matching add-on package as the README says. Check that Arc shows no warning for Save to Taste. Open a public page and press <kbd>⌃</kbd><kbd>⇧</kbd><kbd>S</kbd>. Taste should show the page within a second, with its link, then the visible screen, then the whole page. The badge should read OK.
2. **Live cards with Reduce Motion.** Turn on Reduce Motion in System Settings, Accessibility, Display. Moving cards should hold a still with a play control, and pressing it should play only that card.
3. **Guide examples with Reduce Motion and sound.** Open the Guide, open Easing and press Play. It should move only on the press. Turn on Reduce Motion and press Play again. The example should jump to its end, with a line saying so. Open Pitch and press Play. You should hear a short tone only on the press.
4. **Live craft labels.** With labels on and a daily limit set, save a public page using the add-on or request craft words from an existing reference. Manual saves alone should send nothing. A live label check spends requests from the Claude plan on this Mac; use `TASTE_CLAUDE` with a local recorder for the manual-save privacy check.
5. **A share read on another computer.** Prepare a share of one reference with one copy. Hand only the prepared folder to a reader on another computer. The reader should identify the reference, the part to study and the note without opening Taste. The picture's SHA-256 should match the one in `share.txt`.
6. **Guide examples in the Mac app, by ear.** In Taste itself, not a browser, open the Guide and check that the tiles are drawn.
   - Open Kerning and move its slider, then open Easing and switch its versions.
   - Drag the handle in Affordance, then move it with the arrow keys.
   - Open each Sound word, then Game feel, Reward schedule, Pacing and Delight, and press Play in each version. Each should play a short, quiet sound only on the press. The versions should sound different in the way the example's caption says. Delight's Plain version is silent on purpose.
   - Narrow the window below 700 px. The examples should shrink with it and stay whole.

## Interface copy

The installed Taste Skill's copy checker reads exported public-sample views of the app:

```sh
node .agents/skills/design-taste-frontend/scripts/copy-lint.mjs exported-views/*.html --kind software
```

Run it only on views of a library holding public examples, never on private library contents.
