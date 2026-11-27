# Craft vocabulary

Open this on a design ask, when a plain observation needs a sharper name. Do not read it into every task, tag every reference, or use it as a checklist.

Start with the source and the scope the captain shared. For a whole site, notice how its parts work together before isolating a detail. For a part, stay with the pointed moment, region, or action. Say what you can see or hear, give it a craft name when useful, and say what effect you think it has. A source anchors the word or shows an example; an effect is a hypothesis to check in the new context, not a proven preference.

> At **[part or moment]**, I saw or heard **[plain cue]** (**[craft word]**). It may **[effect]** here. I would **[match exactly, match and adapt, or take the feel only]** because **[reason]**.

The [first slide’s 28 visible words](../research/media.md#slide-1-vocabulary-to-reach-for-when-plain-words-are-not-enough) are included, not treated as the limit. The second slide asks whether you can describe what you like after playing games, trying tools, studying industrial design, learning motion, and watching films. Use those as places to look, not style rules. Clay and Dia are real whole-site shares; the cues below separate a visible choice from a reading of why it works.

## Type

| Word | Plain meaning | Observable cue | Source | Effect to check |
| --- | --- | --- | --- | --- |
| Kerning | Spacing adjusted for a specific letter pair. | The gap in “AV” feels wider than its neighbors despite equal mechanical spacing. | [MDN: Font kerning](https://developer.mozilla.org/en-US/docs/Web/CSS/font-kerning) | A headline reads as words instead of isolated letters. |
| Tracking | Overall space between letters across a run of type. | A whole label grows airier while letter shapes stay the same. | [MDN: Letter spacing](https://developer.mozilla.org/en-US/docs/Web/CSS/letter-spacing) | Small labels remain readable; tight type does not fuse. |
| Leading | Baseline-to-baseline spacing between lines. | Descenders on one line approach ascenders on the next. | [MDN: Line height](https://developer.mozilla.org/en-US/docs/Web/CSS/line-height) | A reader can find the next line without losing their place. |
| X-height | Height of the lowercase body, measured on “x.” | Two faces at the same size have visibly different lowercase bodies. | [Google Fonts: X-height](https://fonts.google.com/knowledge/glossary/x_height) | Body text feels larger without enlarging nominal size. |
| Type scale | Deliberate set of sizes for different roles. | Heading, paragraph and caption sizes recur instead of changing arbitrarily. | [Material: Type scale](https://m3.material.io/styles/typography/type-scale-tokens) | Readers can recognize a text role before reading it. |
| Line length | Width of a reading line, often counted in characters. | A long line makes the return to the next line a larger eye movement. | [WCAG: Visual presentation](https://www.w3.org/WAI/WCAG22/Understanding/visual-presentation.html) | Paragraphs remain easy to scan at wider sizes. |
| Tabular numbers | Digits with equal advance widths. | The column or counter stays aligned when “1” changes to “8.” | [MDN: Numeric font variants](https://developer.mozilla.org/en-US/docs/Web/CSS/font-variant-numeric) | Changing values do not appear to jump; magnitudes compare easily. |

## Hierarchy and layout

| Word | Plain meaning | Observable cue | Source | Effect to check |
| --- | --- | --- | --- | --- |
| Information hierarchy | The order in which information is meant to be understood. | Clay's main claim is much larger than the explanatory text beside it. | [Clay homepage](https://www.clay.com/) | Readers can say what matters first and find the next detail. |
| Visual weight | How much a thing attracts attention through size, contrast or position. | The curling crest dwarfs the small mountain in Hokusai's print. | [The Great Wave](https://www.artic.edu/artworks/24645/under-the-wave-off-kanagawa-kanagawa-oki-nami-ura-also-known-as-the-great-wave-from-the-series-thirty-six-views-of-mount-fuji-fugaku-sanjurokkei) | A dominant first read can coexist with a quieter second one. |
| Optical center | Where an object looks centered, which can differ from its measured center. | A centered play triangle looks left-heavy until nudged right. | [Material: System icons](https://m2.material.io/design/iconography/system-icons.html) | Asymmetric controls look visually balanced without changing their hit area. |
| Negative space | Unoccupied space around or between elements. | Open sky separates the crest from the mountain in *The Great Wave*. | [Getty: Space](https://www.getty.edu/education/teachers/building_lessons/formal_analysis.html) | The quiet part remains distinguishable instead of disappearing into the busy part. |
| Proximity | Grouping that comes from being close together. | A caption sits closer to its picture than to the next picture. | [NN/g: Proximity](https://www.nngroup.com/articles/gestalt-proximity/) | Readers match related content without adding boxes or rules. |
| Alignment | Placement along a shared line or edge. | Separate headings and paragraphs begin at a common left edge. | [Material: Layout](https://m2.material.io/design/layout/understanding-layout.html) | Related sections read as a sequence rather than drifting independently. |
| Grid | Reusable arrangement of columns, rows and gaps. | Section widths and edges recur at multiple scroll positions. | [MDN: Grid layout](https://developer.mozilla.org/en-US/docs/Web/CSS/CSS_grid_layout) | A layout can resize without losing its grouping or scan path. |

## Color, artwork, and 3D materials

| Word | Plain meaning | Observable cue | Source | Effect to check |
| --- | --- | --- | --- | --- |
| Accent color | Color used selectively to bring a few elements forward. | Clay puts its lime action against a dark green field and a quieter white action. | [Clay homepage](https://www.clay.com/) | The intended action stands out without relying on color alone. |
| Value contrast | Difference in how light or dark two areas appear. | The light headline remains separate from the darker field in grayscale. | [WCAG: Contrast](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) | Text and necessary controls remain readable even when hue is hard to distinguish. |
| Saturation | Strength or vividness of a color rather than how light it is. | Bright small shapes stand out against quieter green hills in Clay's hero. | [Getty: Color](https://www.getty.edu/education/teachers/building_lessons/formal_analysis.html) | A vivid detail attracts attention without making the entire surface compete. |
| Visual metaphor | An image that explains one idea by depicting another. | Clay's funnel, tubes and ramps form a toy machine beside its claim about building systems. | [Clay homepage](https://www.clay.com/) | Viewers understand connected steps rather than just seeing decorative objects. |
| Framing | What the bounds include, exclude or cut off. | *The Great Wave* keeps the boats and distant mountain inside the same field as the crest. | [Yale: Film analysis](https://filmanalysis.yale.edu/) | The composition supplies enough context for the intended reading. |
| Texture | Surface detail that suggests how a thing would feel. | Clay's hills have visible grain; the tube reads smoother. | [Getty: Texture](https://www.getty.edu/education/teachers/building_lessons/formal_analysis.html) | Surfaces read as different materials even without labels or touch. |
| Roughness | How broadly a surface scatters reflected light. | A matte surface has a soft, broad highlight; polished material has a tighter one. | [Blender: Principled BSDF](https://docs.blender.org/manual/en/latest/render/shader_nodes/shader/principled.html) | A rendered object looks matte or polished as intended, rather than uniformly plastic. |
| Bevel | A softened edge between two faces. | The corners of Clay's wooden steps catch a thin band of light. | [Blender: Bevel modifier](https://docs.blender.org/manual/en/latest/modeling/modifiers/generate/bevel.html) | Edges reveal volume and feel physically plausible at the intended size. |
| Contact shadow | Shadow closest to where surfaces meet. | The dark area under a foot is tightest where it meets the ground. | [Blender: Lights](https://docs.blender.org/manual/en/latest/render/lights/light_object.html) | Objects appear grounded instead of floating unintentionally. |

## Motion

| Word | Plain meaning | Observable cue | Source | Effect to check |
| --- | --- | --- | --- | --- |
| Easing | How speed changes across a move. | A panel moves quickly at first and slows as it lands. | [MDN: Easing functions](https://developer.mozilla.org/en-US/docs/Web/CSS/easing-function) | The arrival feels settled without making a frequent action slow. |
| Duration | Elapsed time from motion start to finish. | Two panels travel the same distance but one settles sooner. | [MDN: Transition duration](https://developer.mozilla.org/en-US/docs/Web/CSS/transition-duration) | Motion is long enough to orient, short enough not to delay work. |
| Stagger | Offset in start times across related actions. | A line of items enters one after another rather than together. | [Motion: Stagger](https://motion.dev/docs/stagger) | The order guides attention instead of delaying the last useful item. |
| Spring | Motion with inertia and damping toward a resting point. | A dragged control can overshoot and settle rather than stopping at constant speed. | [Motion: Spring](https://motion.dev/docs/spring) | It feels responsive to the input, not bouncy for its own sake. |
| Shared element transition | One perceived object continues from one state to the next. | A selected thumbnail appears to become the larger preview. | [MDN: View transitions](https://developer.mozilla.org/en-US/docs/Web/API/View_Transition_API/Using) | People can tell that the detail belongs to the item they selected. |
| Interruptible animation | Motion can change course when input changes before it finishes. | Closing mid-open reverses from the current position rather than snapping to an endpoint. | [Animation Vocabulary](../research/skills.md#pointers) | The interface follows a fast second input instead of making people wait. |
| Origin-aware animation | Motion appears to come from the control or location that triggered it. | A menu expands from its button rather than the center of the window. | [Animation Vocabulary](../research/skills.md#pointers) | People can trace the new surface back to what they did. |
| Scroll-linked motion | A visual change follows scroll position rather than a fixed wall-clock duration. | Scrubbing back to the same position returns an element toward the same pose. | [MDN: Scroll-driven animations](https://developer.mozilla.org/en-US/docs/Web/CSS/CSS_scroll-driven_animations) | Scroll explains progression, including when reversed or with motion reduced. |

## Interaction

| Word | Plain meaning | Observable cue | Source | Effect to check |
| --- | --- | --- | --- | --- |
| Affordance | An action that an object or interface makes possible. | A handle can actually be grabbed; its shape is the cue, not the affordance itself. | [Don Norman: Signifiers, not affordances](https://jnd.org/signifiers_not_affordances/) | People can tell what action is available and successfully do it. |
| Touch target | Area that receives a tap, which can exceed the visible icon. | Tapping just outside a small glyph still activates it without hitting a neighbor. | [WCAG: Target size](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) | People can act accurately without precise finger placement. |
| Focus state | Visible indication of where keyboard input is directed. | Tabbing moves a discernible outline from one control to the next. | [WCAG: Focus visible](https://www.w3.org/WAI/WCAG22/Understanding/focus-visible.html) | A keyboard user can predict which control will respond. |
| Empty state | What a view shows when there is no content to display. | A new library explains how to save; a search with no matches explains how to recover. | [NN/g: Empty states](https://www.nngroup.com/articles/empty-state-interface-design/) | People can distinguish a fresh start, no results and a failure. |
| Progressive disclosure | Show basics first and reveal further controls or detail when relevant. | A clothing filter shows common sizes first and opens additional options on demand. | [NN/g: Progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/) | Routine choices stay quick without making expert options undiscoverable. |
| Optimistic update | Show an expected result before confirmation, with recovery if it fails. | A saved mark appears immediately; a failed write undoes it and explains why. | [React: useOptimistic](https://react.dev/reference/react/useOptimistic) | The UI feels prompt without claiming a failed change was kept. |
| Layout shift | Content unexpectedly moves as the page updates. | A newly loaded image pushes another control away just before a click. | [web.dev: CLS](https://web.dev/articles/cls) | The target stays where the reader expects it. |
| Product in use | Evidence of an action and outcome, not just a picture of the interface. | Dia puts browser actions and responses inside its browser demonstration. | [Dia homepage](https://www.diabrowser.com/) | A reader can retell how the feature helps without inferring it from decorative UI. |

## Sound and wording

| Word | Plain meaning | Observable cue | Source | Effect to check |
| --- | --- | --- | --- | --- |
| Diegetic sound | Sound that comes from within the scene or game world. | A panel clicks when it closes on screen; a music bed may have no source in the scene. | [Yale: Sound](https://filmanalysis.yale.edu/sound/) | The cue makes the action feel located and coherent; the action still reads when muted. |
| Sound bridge | Sound from one shot or scene carries into another. | A voice or ambience continues over the cut before its source changes. | [Yale: Sound](https://filmanalysis.yale.edu/sound/) | The cut reads as connected rather than as a break in attention. |
| Attack and decay | How quickly a sound rises and fades. | A sharp tap dies quickly while a chime lingers over subsequent action. | [Ableton: Amplitude envelope](https://learningsynths.ableton.com/en/envelopes/amplitude-envelopes) | A completion cue is distinct without covering the next cue. |
| Action label | Wording that says what a control will do. | “Get a demo” names an outcome more clearly than “Continue.” | [Clay homepage](https://www.clay.com/) | A person can predict the next step before committing. |
| Information scent | Clues in words and context about what a link will lead to. | “Explore data marketplace” names a destination, unlike “Learn more” alone. | [NN/g: Information scent](https://www.nngroup.com/articles/information-scent/) | Readers can choose the right link without trial and backtracking. |
| Recovery copy | Words that say what happened and how to recover. | A failed save distinguishes retained input from unsaved changes and offers the next action. | [NN/g: Error messages](https://www.nngroup.com/articles/error-message-guidelines/) | A person can recover without interpreting a code or losing their work. |
