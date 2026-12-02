# Storytelling

The words around the game, from the low-fidelity wireframes (5 screens): a Start button in the room, the
story's scroll and the chapter's title in a darkened room before the island appears, and the freed dragon's two
pages above it. Then the ride: the player flies on the dragon's back through a night sky in a full immersive space
and feeds it in a sky that grows harder as they do well (chapter II); every fruit lights a petal of a star medallion in the sky, and once the
dragon is full it flies into the medallion's heart, where the story ends.

## The screens

| # | Step (`StoryStep`) | Where | Text | Moves on |
|---|---|---|---|---|
| 1 | `start` | Launch window (plain, no glass) | The game's name, **ترنج**, written on (see [The title](#the-title)); **Start**, as wide as the name, with a ring light; under it **Settings**, the same size without the ring light, which opens the Settings window in this window's place (see [Settings](#settings)) | Start opens the immersive space; until it has built its world (island, dragon, fruit: a few seconds) the dragon tangles and untangles with "Loading…" in place of Start (see [The loading animation](#the-loading-animation)), then the window steps aside (`UntangleViewModel.isWorldLoaded`) |
| 2 | `scroll` | In front of the player's eyes | The story's scroll: the chapter's story in Persian Nastaliq, down to its painting of the tree and the dragon (see [The story's scroll](#the-storys-scroll)) | Pull it open (or pinch it), drag the paper up to the painting, **Continue** (or **Skip the story**): it rolls up and fades away |
| 3 | `chapter` | Same spot | **Chapter I** / Patience is bitter, but its fruit is sweet. | Tap the text: the island fades in |
| – | `adventure` | A little below the gaze, like the subtitles | No story text: the island, its fruit, the dragon and its puzzle. Until the first ingredient is found, a hint says what to do: **Look at a fruit on the tree and pinch to pick it** / Every fruit hides an ingredient. Find three to brew the elixir that soothes the dragon. (`TreeHintView`; hidden while a fruit is close) | The dragon is freed |
| 4 | `gratitude` | Above the dragon | **Thank you** / You freed me from the demon's curse. / You don't need to be afraid. | Tap the text |
| 5 | `safety` | Above the dragon | **Thank you** / Child of the King, I will take you to safety. / Are you ready? | Tap the text (its hint says **I'm Ready**): the room goes dark, the ride's space takes over |
| – | `ride` | Full immersion | While the ride's world loads (the dragon, the sky, the clouds, the fruit, the sounds: a few seconds in the dark), a loading screen placed once 1.2 m in front of the eyes: the loading animation and "Loading…" on glass (`RideLoadingView`, like the launch window's while the island is built; the ride is built in a task, not in the `RealityView`'s `make`, whose entities show only once it returns). Once it is built, chapter II's name in its page's frame, in the world where the eyes are then: **Chapter II** / Havā-tō dāram: I have your back (`StoryStep.rideTitle`, `RideTitleView`), "Tap to continue". The ride waits for that tap (`RideStatus.isChapterOpened`; debug `-StorySkipsChapterTitle` skips it). Then no page: out of the dark, on the dragon's back; while the hands don't hold the horns, a hint over its head shows how (pinch with both hands) | Tap chapter II's name; then the dragon arrives (3.5 s) |
| 6 | `secondChapter` | In front of the eyes, above the dragon's head | Feed the dragon the right plants. (no title: chapter II was named before the ride; the bananas get their own hint when the sky first has them) | Tap the text |
| – | `feast` | Above the dragon's head | No page and no bar: fruit in the sky, harder as the player does well; the medallion in the sky shows how far the feast has come, and a few words over the dragon's head say what happens (stage hints, a banana, poison); see [Chapter II: the feast](#chapter-ii-the-feast) | The 10th fruit eaten ("The dragon is full!") and the medallion complete, swelled for 2.5 s; or a poisoned fruit taking back the last petal (`feastFailed`) |
| 6b | `feastFailed` | In front of the eyes | **The poison won** / The shamseh's glass is broken. / Feed the dragon again. (2.2 s after the last petal shattered, `DragonFeast.Settings.failurePause`) | Tap the text (its hint says **Try Again**): back to `feast`, a new feast from an empty medallion |
| – | `finale` | Full immersion | No page: the dragon roars, turns to the medallion on its own and flies into its heart through a rush of light (`ShamsehFinale.swift`); the light fills the view | 6 s at most turning, 7 s of flight, 1.2 s of light |
| 7 | `epilogue` | In front of the player's eyes, in the light | **Home at last** / The dragon is full, and the curse is gone. / Thank you for flying with it. | Tap the text (its hint says **The End**) |
| – | `ended` | – | No text: the ride's space closes and the launch window comes back | – |

Text changes from the wireframes: "ti safety" → "to safety", "Dont need to be afraid" → "You don't need to be
afraid.", and the curse is named after the scroll's story ("the curse of XXX" → "the demon's curse"); the
player is the king's lost child. The narrator's "What are you searching for?" page became the scroll. All the
pages' text lives in `StoryStep.page` (chapter II's name, shown once the ride is built, in `StoryStep.rideTitle`); the scroll's, in `Assets/Scroll/make_scroll_page.swift`.

## How it works

- **State machine** (`Model/Story/`, no SwiftUI or RealityKit): `StoryStep` holds the pages (title, lines,
  anchor, how to move on) and what each step does to the room; `StoryViewModel` moves through them:
  `begin()` (Start), `advance()` (tap or answer), `dragonFreed()`, `dragonRecaptured()` (`restartScene()` puts the
  dragon back on the island: its words come again next time), `rideArrived()`, `showFeast(_:)` (the feast's
  tally, `FeastProgress`, assigned only when it changes), `feastFailed()` (the poison took back the last petal:
  `feastFailed`, whose answer starts the feast over), `feastCelebrated()` (the feast finished and the medallion
  celebrated: `finale`), `rideEnded()` (the dragon in the medallion's heart: `epilogue`), `reset()` (the space
  closed).
- **The immersive view connects it to the dragon**: `UntangleViewModel.isSolved` → `dragonFreed()`. The free
  dragon stays in the play area, celebrating, for as long as the player needs. The story reaching `ride`
  (`isFullyImmersed`) → `DragonImmersiveView.handOverToRide()`: the room stays dark with the island fading for
  1.2 s, the mixed space closes and `DragonRideView` (full immersion) opens; if it cannot, the game starts over
  from the launch window.
- **The ride** (`Model/Ride/`, `Views/Ride/`): `DragonRide` is the flight (the hands on the horns turn, climb and
  boost it; without hand tracking an autopilot flies), the sky moves around the player; `DragonFeast` is chapter
  II (see below). **The End** (`ended`) or the Digital Crown closes the space: the game resets and the launch
  window comes back.
- **Dimming**: every step with a page darkens the passthrough with `.preferredSurroundingsEffect(.dark)` (the
  system's own dimming of the room, applied to the immersive space). While the dragon speaks, focus mode also
  fades the island, tree and fruit to 25% (`SceneFocus.dragon`), so only the dragon and its words stand out.
- **Reveal**: the island, the dragon and the orchard are built when the space opens but added
  to the scene only when the story reaches `adventure` (`HiddenWorld` in `DragonImmersiveView`); island and
  dragon start at opacity 0 and focus mode fades them in. Until then nothing can be tapped by mistake and the
  dragon does not fly.
- **The page** is one RealityView attachment (`StoryPanelView`), never disabled: between pages and during the
  game it shows nothing. `StoryPanelSystem` places it:
  - the narrator's pages 1.3 m in front of the eyes, 8 cm below them, world-locked; looking more than 35° away
    brings the page back in front of the player, and so does moving 30 cm (standing up, walking) (lazy follow,
    never stuck to the head);
  - the dragon's pages 20 cm above the highest point of its body, over its middle, following it as it moves;
  - `BillboardComponent` keeps the text facing the player.
- **Look**: the design team's Lotus UI kit ("clear glass, no tint"): every page is 720 × 200 pt of clear glass
  in their tile frame (`ChapterPanelFrame`, an image with a see-through middle). A chapter's page names it in
  spaced gold capitals over its proverb; the others have a serif title over their lines, in white italic.
- **Interaction**: every page is one big plain button (look at it, it highlights; pinch to go on), with a hint
  under its words and an accessibility hint. The hint is "Tap to continue", or a question's answer
  (**I'm Ready**, **The End**). Pages cross-fade (0.6 s).

## The story's scroll

The chapter's story, *The King's Tree* (درخت شاه), on a Persian scroll (*tumār*), in the game's low-poly airbrush
style: a paper with an ornamental border, the story in Nastaliq and, at its end, a painting of the island, the tree
and the dragon. It floats closed in front of the player in the darkened room; they pull its bottom roll down to
open it (or pinch it), drag the paper up to read, and once the painting is in sight **Continue** rolls it up and
it fades away: the chapter's title comes next. **Skip the story** does the same at any time.

The story, in English: the narrator reads it when the scroll opens (below), with these words as subtitles:

> Once there was, once there was not. Long ago, a king planted a tree on an island floating between earth and
> sky. Its fruit held the light of fallen stars. And curative powers. To guard it, the king called on an old
> friend: a dragon of the sky.
> But a demon wanted that light. He could not take the fruits, so he put a curse on the dragon: circle the tree
> forever, if you leave it you will not be able to move. He hunted the king's family until the world forgot them.
> If the dragon leaves, its body knots tighter, and its heart grows angrier.
> Only an elixir brewed from the tree's own fruit can soften the curse, and only patient hands can untie what it
> has knotted. The demon believed no hands were left to pick the fruit.
> But one child of the king's line survived, and never knew it. The tree remembers you.
> Patience is bitter, but its fruit is sweet.

- **The page** (`ScrollPage.jpg`, 1536 px wide) is made by `Assets/Scroll/make_scroll_page.swift` from two
  images made with ChatGPT in the game's style, with a screenshot of the island as reference and without any text
  (image models cannot write Persian): the paper (`paper.png`) and the painting (`painting.png`). The script sets
  the title in the paper's cartouche and the story in Noto Nastaliq Urdu (it comes with macOS; any Nastaliq font
  installed on the Mac works, the font is not shipped), in the game's indigo, then the proverb in pink and the
  painting. It lengthens the paper as the story needs without stretching its border: the band of side borders is
  repeated one period of their pattern (216 rows) at a time, then each row of the band is evened out to the
  average of its neighbours, so the paper's airbrush gradient leaves no line at the joins. A new `paper.png` needs
  its measurements (header, footer, cartouche, borders, period) updated at the top of the script. Run it from the
  repository's root (`swift Assets/Scroll/make_scroll_page.swift`) after changing the text or the images: the
  scroll takes its length from the page's proportions.
- **The paper** (`ScrollRoll`, no RealityKit) is a port of the design team's Blender scroll
  (`Assets/Scroll/scroll_rollable_5.blend`, node group "Scroll Roll"): each roll is an Archimedean spiral that
  keeps the paper's length, curling towards the reader with the page inside, and the open paper has their gentle
  wave. Theirs opens from the middle; this one opens from the top (the bottom roll lets the paper out) and the
  paper slides through the window, so a page longer than the window can be read. A violet silk lead at each end
  stays around the rods.
- **The mesh** (`ScrollPaper`, `Views/Story/ScrollScene.swift`) is a `LowLevelMesh` (~700 vertices) rewritten
  in place whenever the pose changes: the front, smooth, with the page unlit in its painted colours, and the back
  in flat facets, like the rest of the game. A box collider around paper and rods takes the gestures.
- **Its look** (`ScrollLooks`): the design team's airbrush shader graph, loaded from the island's file
  (`Airbrush_Trunk`) and recoloured through its parameters (`Stop0Color`…`Stop3Color`, `EmissionBoost`): the
  silk in the flowers' violet, the paper's back in cream, the rods in the trunk's colours, low-poly prisms with a
  gold crystal at each end like the island's floating gems. Without the island's file it falls back to plain
  colours.
- **The player** (`StoryScroll`, no RealityKit): closed, a drag down opens it (past 30% it opens all the way,
  otherwise it closes again); open, the paper follows the hand up and down; at 97% the painting is in sight and
  **Continue** appears under it (`ScrollHintView`, an attachment placed by `ScrollSystem`). Closing rolls the
  paper up, then it fades; `isDone` moves the story on (`DragonImmersiveView`).
- **Where it floats** (`ScrollSystem`): 0.95 m in front of the eyes, its window's top 19 cm above them (the open
  page a little below), facing the player; it waits for head tracking (up to 3 s) so it appears in front of the
  real eyes, and glides back in front of them if they look more than 40° away or move 30 cm, never while they hold
  it. Under it, `ScrollHintView` (placed from its real size, its top 2 cm under the bottom roll): the hint,
  **Continue** or **Skip the story**.
- **The narration** (`StoryNarration`, `StoryNarrator`): the story read by ElevenLabs voices (Eleven Multilingual
  v2, made in Pika's Speech Studio; scripts in `Arte-1/docs/narration-prompts.md`), one recording a language
  (`StoryNarration.Recording`): English (`StoryNarration.m4a`, 55 s), Persian (`StoryNarration_fa.m4a`, 75 s, Eleven
  v3), Italian (`StoryNarration_it.m4a`, 57 s) and German (`StoryNarration_de.m4a`, 59 s), sources in `Assets/Audio/story_narration*.mp3`. The player hears their
  choice in Settings > Language > Voice, else the text's language, else the headset's; English while a language
  has no recording (`GameSettings.voiceLanguage`). Every recording reads the same 15 sentences (`StoryNarration.lines`),
  so the subtitles are in the text's language with the voice's times, and the paper follows the voice heard. Each
  recording's times were found with whisper.cpp (its words say which word opens each sentence) and ffmpeg's
  silencedetect (the end of the pause before it is the start), checked on the English take against its known times
  (all 15 within 0.01 s): `Assets/Audio/narration-timing/time_cues.py` does it for a new recording. Whisper's base
  model hears Persian badly (47% of the words): the Persian starts were checked against the words it did hear. It starts when the scroll opens, in the player's ears like the music, which steps back
  under it (`GameMusic.duck`); Continue or Skip fades it out. The subtitles are one cue a sentence (the long one in
  two), each starting where the voice starts that sentence after a pause in the recording, so a new recording
  needs new times (`StoryNarration.cues`). The subtitles (`StorySubtitleView`) float a little below wherever the
  player looks, like visionOS's Live Captions, so they are read without bending the neck (under the scroll they
  were too low): 15° below the gaze, 0.8 m away (in front of the scroll), on a dark background over the scroll's
  writing. They follow lazily (`GazeFollow`): the small movements of reading leave them still, a turn of more than
  12° makes them glide after the gaze. The paper moves with the voice (`StoryNarration.pageProgress`): from 7 s
  it scrolls down so the painting comes into the window as the narrator says "The tree remembers you"; once the
  player drags the paper, it is theirs.

## Chapter II: the feast

**Flying.** A **pinch with both hands** holds the horns (`Pinch`: thumb and index tips closer than 2 cm, let go
past 4.5 cm, so tracking wobbles never drop it); where the pinches are taken is "straight and level", wherever the
player holds them. From there the arms lead: moved to a side (20 cm) turn that way, raised climb, lowered dive,
**pushed forward (20 cm) speed up** from 3 to 6.5 m/s. Letting go of either hand releases the horns: the dragon
glides straight and levels out, and the next hold starts level again. While the hands don't hold, a hint over the
dragon's head shows how (`HornsHintView`; after a hold it waits 1.5 s, so a hand let go to snap the fire does not
bring it back). The horns' outer halves glow blue (`HornGlow`), brighter while the hands are off them, so
the player sees where to take hold. The view never rolls or sways: only the dragon leans.

**The night sky** (`RideScenery`, `RideAirbrush`, `RideShapes`): an almost black airbrush
dome with stars and sparkles, no painted clouds (`RideSky.jpg`, `Assets/Blender/ride-sky/make_ride_sky.py`),
floating Persian lanterns and mountain peaks far below (made in code, shaded with the cloud asset's airbrush
material, recoloured from `RidePalette`), a twinkling glitter wound around the dragon, which glows. The
clouds are 3D, like cut paper (`RideShapes.cloud`: lobes, spiral curls and a long tail, airbrushed like the
mountains, see-through), passing all around at the dragon's height, never in the middle of the view.

**The lace and the stained glass** (`RideGlass`, `RideGlass.usdz`, made by `Assets/Blender/ride-sky/make_glass_sky.py`
and `make_glass_material.py`): a faint lace cap of Persian geometry over the top of the sky (a rosette, rings of
khatam stars and flowers, a net, a scalloped border well above the horizon), airbrushed in the night's dark colours
and added to the painted sky, with glitter along its edges. Over the shamseh its border rises into a pointed arch,
like a mihrab's: the lace turns to put it there (`RideGlass.align`), so lace and medallion never cross. The
shamseh's tiles are stained glass (`ShamsehGlass`): a light wanders behind the medallion and the glass glows in its
own colours where it passes; its colours run round the medallion like a wheel (each fruit pulls its petal a
little), a poisoned fruit darkens the last petal for a moment, and once complete it all warms to gold. The painted
sky (`RideSky.jpg`) no longer has its crescent moon.

**What the sky costs.** The ride draws all of it 90 times a second, for both eyes, and it used to drop frames
while the player fed the dragon: ~1.6 M triangles and ~500 draws a frame, most of them never seen. Now:
- **the specks** of air are icosahedra (`RideShapes.speck`, 20 faces): a generated sphere has ~8,000 triangles, and
  160 specks a few centimetres across cost ~1.3 M a frame for dots;
- **the fruit** are light copies of the orchard's (`Sky<Name>.usdz`, made by
  `Assets/Blender/sky-fruit/make_sky_fruit.py`, usage in its header): the parts hidden inside a whole fruit (the
  apple's flesh, the pomegranate's 40 seeds, the pineapple's flesh, the banana's flesh and pith) left out, one mesh
  a material, ~3,000 triangles each instead of up to 43,000, the same materials. Twelve of them went from ~275,000
  triangles and ~220 draws to ~45,000 and ~80 (the orange still comes from `OrangeRig`, 27 parts). The script checks from six
  sides that the hidden parts never show and that the outline stays the original's;
- **a fruit that comes back** with another look takes a spare one (`DragonRideSceneBuilder.spareCount` of each
  look, cloned while the ride loads, disabled in the sky) instead of cloning up to 45 parts mid-flight, which
  made the frame stutter;
- **the glitter** sheds 320 specks a second a spark (it was 480), and its 8 emitters are written only when their
  rate changes enough (`ElixirRig.emit`), not every frame;
- **the mountains** draw their outer faces only (back faces culled): translucent and big in view, their far sides
  drawn behind the near ones doubled their cost;
- **the dragon** casts no grounding shadow in the sky (nothing to fall on), and **its fire's** flames grow ×5, not
  ×7: close to the eyes, the biggest covered much of the view in blended light.
- **the shamseh's stained glass** (`ShamsehSky.shine`) writes each tile's material once a frame, its glaze and the
  wandering light together (it wrote the lit petals' twice); **the lace** is one sphere (~8,000 triangles) drawn
  first of the sky's see-through things (`RideGlass.sortGroup`).

**A sky that grows harder** (`DragonFeast.difficulty`, 0…1): **10 fruit** to eat, 7 in the sky at a time, new
ones ahead as the old are passed, and no waves and no pauses. The ride makes some players dizzy (the sky turns
around them in every turn), so the chapter is short and gets hard quickly instead of long:
- each fruit eaten raises the difficulty by 0.1, plus 0.04 for each fruit before it in a streak (up to two; a
  banana or a poisoned fruit breaks the streak). Without a slip, bananas come with the 2nd fruit, poison with the
  3rd, the last stretch with the 5th and the hardest sky with the 7th: the last four are eaten in it;
- a poisoned fruit lowers it by 0.12, and after 10 s without eating it falls by 0.02 a
  second: a player who struggles gets help.

The difficulty sets the new fruit (`DragonFeast.Settings.levels`; between two levels the values ease from one to
the next, but a kind of fruit comes only with its stage, and its hint):

| Stage, from difficulty | Bananas | Poisoned | Aim help (good fruit drift to the mouth within) | Swing (to either side) | Hint (the first time the stage is reached) |
|---|---|---|---|---|---|
| 0, 0 | – | – | 3.2 m | – | Fly into the fruit; push the horns forward to fly faster |
| 1, 0.15 | 30% | – | 2.8 m | – | Bananas: the dragon spits them out (a waste of time) |
| 2, 0.4 | 15% | 30% | 2.4 m | 0.15 m | Poisoned fruit: avoid them, or let go of a horn and snap your fingers to breathe fire |
| 3, 0.75 | 10% | 45% | 2.1 m | 0.3 m | The last stretch: the fruit dodge and less help aiming |
| hardest, 1 | 10% | 55% | 2 m | 0.4 m | – |

The fruit swing slowly from side to side across the flight (4 s a swing; one being pulled in stops). The hard sky
is hard in what to eat and what to burn more than in aiming: with the aim helped down to 1.2 m and swings of 1 m,
lining up each fruit took many more turns and the ride ~40 s longer. A headless simulation of the feast with a bot
rider (the real model, 300 rides) gave ~36–40 s instead of the four waves' ~64–69 s, and about a third less turning
of the view (~700–830° instead of ~1050–1250°); real riders are slower than the bot. The 10th fruit eaten, "The
dragon is full!" while the medallion celebrates, then the finale.

**The shamseh** (`Shamseh`, drawn by `ShamsehSky`): a Persian star medallion hung far away over the way ahead when
the feast begins, its strapwork faint. Every fruit the dragon eats glazes one of its petals in that fruit's colour;
there is a petal for every fruit to eat (`DragonFeast.Settings.totalGoal`: a ten-pointed shamseh). A poisoned
fruit takes back the last two petals (`Shamseh.uncolour(last:)`), and they **shatter like glass**
(`ShamsehSky.shatter`): each petal's tile goes at once and its shards take its place, in its own glass
(`Shamseh.shards`: each triangle of the tile's fan split around a point inside it, 4 shards each, 24 a petal, made
with the medallion so nothing is built mid-flight); for 0.18 s they crack apart (each shrinks to 86% about its
centre, opening the cracks), then they are thrown out of the medallion and towards the player, spinning and
falling, fading out by 1.7 s. The kites beside them fade.
Complete, its star lights up in the dragon's blue, the lines and kites turn gold and it swells for 2.5 s; then the
dragon flies into its heart (`DragonRide.destination`) and the story's last page shows in the light there (the
light widens to 2.4 m around the player, past the page).

**Poison.** A poisoned fruit is one the dragon likes, darkened to a sickly purple with a faint green glow
in a clinging green haze (its own model, tinted: no new asset), turning slowly. Eaten, it takes back **2 of the
fruit eaten** (`DragonFeast.Settings.poisonCost`; their petals shatter): it coughs smoke from its nostrils, its head
droops and sways, and for 3 s it flies slower (its body
sways, never the view). It growls, sick, from its mouth (`DragonSick`), and a sour hit of poison (`PoisonSting`)
plays in the player's ears like the music (`DragonRideComponent.ears`, channel audio), so the wind never covers it. The aim's help never pulls poison to the mouth. A poisoned fruit that
leaves nothing eaten (the medallion back to 0, or poison with nothing eaten yet) **fails the feast**
(`DragonFeast.Phase.failed`): the sky clears, the dragon flies weak, and once the glass has fallen
(`failurePause`, 2.2 s) the `feastFailed` page offers **Try Again**: a new feast from an empty medallion, the
difficulty back to the start. There are no hearts and no bar following the dragon.

**Fire.** A **snap of the fingers** (the gesture learnt for the elixir, either hand) makes the dragon breathe fire
for 0.9 s: a long jet from the middle of its mouth (`DragonRideSceneBuilder.makeFireBreath`, the same fire as the island's
roar, `DragonEffects.fireEmitter`) burns every fruit in a
cone ahead (14 m, ±0.2 rad, plus the fruit's size), with a puff of embers: poisoned fruit are cleared off the way,
a good one burnt is lost. Then it recharges for 2.5 s. Without hand tracking (simulator), a tap on the sky in front of the player
breathes fire like a snap (`StoryViewModel.requestFire()`): an invisible wall 12 m ahead (`RideFireTarget`, ride space,
behind every panel) takes taps only during the feast and only without hand tracking, so the pinches that hold the horns never
breathe fire. The snap and the
steering never fight:
- holding the horns is a pinch (thumb on index), the snap starts from the thumb on the middle finger: to snap, a
  hand lets go of its horn (the dragon glides level meanwhile) and takes hold again after (level again, no swerve);
- the snap is read only during the feast, with `SnapDetector.Settings.whileSteering`: the wrist may move at most
  4 cm between the press and the strike (see the elixir's [snap](../apple-artifact/README.md#the-snap)), so a
  quick move of the horns that curls a hand is not a snap;
- `SteeringHold` (on the pinched hands): while a hand holds the loaded pose, and for 0.35 s after its snap, the steering reads it where
  it was just before, so the dragon does not swerve; a hand that keeps looking loaded (a curled grip) steers again
  after 0.8 s.

**Smoke and fire where they belong.** The stone dragon's `nostrils` and `mouth` markers sit at x = 0, but its head
is not centred there (the snout spans x −2.5…+6.6 cm): smoke and fire came out of the snout's left edge.
`DragonSnout` now measures the snout on the head's meshes when the rig loads: two nostrils either side of its
centre line on the front of the nose, and the mouth halfway between the upper lip and the lower jaw's front edge,
moved with the jaw every frame, so the fire leaves from the middle of the opening, tilted down by half its angle.
```
Sources/Macrowavers/
├── Model/Story/StoryStep.swift          Steps, pages and their text, dimming / reveal / focus rules
├── Model/Story/StoryViewModel.swift     @Observable @MainActor state machine
├── Model/Story/StoryScroll.swift        The scroll in the player's hands: open, read, continue / skip
├── Model/Story/ScrollRoll.swift         The scroll's paper: rolls, window, mesh (port of the Blender roll)
├── Views/Story/ScrollScene.swift        ScrollPaper (LowLevelMesh, rods, collider), ScrollComponent/System
├── Views/Story/ScrollHintView.swift     Under the scroll: what to do, Continue, Skip (attachment)
├── Views/Story/StorySubtitleView.swift  The narrator's subtitles (attachment), StorySubtitleComponent/System
├── Model/Story/GazeFollow.swift         Where the subtitles float: a little below the gaze, following it lazily
├── Model/Story/StoryNarration.swift     The narration's subtitles and their times, the paper following the voice
├── Views/Story/StoryNarrator.swift      Plays the narration in the player's ears
├── Resources/StoryNarration.m4a         The narration (source Assets/Audio/story_narration.mp3)
├── Resources/ScrollPage.jpg             The page, made by Assets/Scroll/make_scroll_page.swift
├── Views/ContentView.swift              Screen 1: the Start button and its ring light (launch window, plain style)
├── Views/ToranjTitleView.swift          Screen 1: the game's name, written on above Start (source Assets/Title/)
├── Views/DragonLoadingView.swift        The loading animation (sprite sheet DragonLoading.png, Assets/Blender/loading-dragon/)
├── Views/SettingsView.swift             Screen 1: the Settings window (pushed in place of the launch window)
├── Model/GameSettings.swift             The player's settings, kept between launches (UserDefaults)
├── Model/GameLanguage.swift             The languages the game is told in; `Locale.words` looks a sentence up
├── Views/GameLanguageEnvironment.swift  `.gameLanguage(_:)`: a view's words in the player's language
├── Views/GameTextScale.swift            Larger Text: how much the panels and their words grow
├── Views/GameContrast.swift             Increase Contrast, Reduce Transparency: a dark backing behind the words
├── Model/Accessibility/GameSpeech.swift VoiceOver: what the 3D things say, and the progress spoken as it happens
├── Views/Untangle/VoiceOverScene.swift  VoiceOver: the 3D things labelled, activate as a tap, progress spoken
├── Model/Untangle/DragonSound.swift     The dragon's sounds, their captions, which sound when, where it came from
├── Views/Untangle/SoundCaptionView.swift  The dragon's sounds captioned under the gaze
├── Resources/Localizable.xcstrings      The string catalog: every sentence the player reads
├── Resources/InfoPlist.xcstrings        The hand-tracking request, translated
├── Views/AppIconMenu.swift              The app icon picker, a row of the Settings window
├── Model/AppIconChoice.swift            The app icons (asset catalog names, titles)
├── Model/Story/MusicTrack.swift         Which track plays at each step (intro, puzzle, farewell, ride)
├── Views/GameMusic.swift                Plays it: channel audio, crossfades, ducks while the dragon roars
├── Views/Story/StoryPanelView.swift     The page (attachment): title, lines, tap / answer
└── Views/Story/StoryPanelPlacement.swift StoryPanelComponent/System: in front of the player or above the dragon
Tests/MacrowaversTests/StoryTests.swift, ScrollRollTests.swift, StoryScrollTests.swift, StoryNarrationTests.swift,
                                         GazeFollowTests.swift
Assets/Scroll/                           paper.png, painting.png, make_scroll_page.swift, the Blender scroll
```

## The title

Above Start, the game's name, ترنج (toranj, the citron), in the design team's lettering (`Assets/Title/toranj.svg`,
exported from Sketch). `ToranjTitleView` draws the SVG's filled shapes in a `Canvas` and writes them on as by a pen:
each letter is revealed along a hand-traced pen line (`Stroke`), stroked thick enough to cover it and trimmed as the
pen moves.

| Time | What |
|---|---|
| 0–0.8 s | ت: down its right horn, round the bowl, up the left horn |
| 0.8–1.2 s | ر: the tail, down to its drop |
| 1.25–1.55 s | ن: down the stem into the fruit |
| 1.55–2.45 s | ج: round the fruit |
| 2.5–3.1 s | The dots pop in: ت's two, right to left, ن's, then ج's inside the fruit |
| 3.2–3.8 s | The leaf unfurls from the fruit |

The pen starts 1 s after the window is in view (visionOS fades it in) and writes the name again whenever the window
comes back: from the Home View, or after the game. With Reduce Motion the name fades in. To change the lettering,
replace the SVG's path data in `ToranjTitleView.Shapes`; the pen lines (`Stroke`) are in the SVG's units.

**Start's ring light** (`RingLight` in `ContentView.swift`): a thin line round the standard capsule in the name's
colours (mostly its oranges, a touch of rose and the leaf's green). Where the eyes are is private, so the system runs
it as hover effects: while the player looks at Start the line brightens, a soft glow appears and the colours go round
the edge (once in 8 s); with Reduce Motion it only lights up.

## The loading animation

Wherever the game loads (the launch window while the island is built, the ride's space while the sky is built) the
stone dragon tangles and untangles in place of the system spinner (`DragonLoadingView`): it ties itself into the
puzzle's knot (`TangleShape.trefoil`), loosens into a triangle and opens into a ring, turning once around, then
ties itself again, 3 s a loop. It is flat, like a 2D drawing: Blender renders the game's own dragon
(`StoneDragon.usdz`, its head and 19 stones at their own distances along the body) from straight above with
Workbench's flat light, one colour a part (the stones from the head's orange through magenta to violet, the
materials' body ramp, the horns blue) and a navy outline, on a transparent background, into one sprite sheet:

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
    -P Assets/Blender/loading-dragon/make_loading_animation.py -- \
    Sources/Macrowavers/Resources/StoneDragon.usdz Sources/Macrowavers/Resources/DragonLoading.png
```

`DragonLoading.png` (~2 MB, Git LFS): 72 frames of 192 px, 9 a row, played at 24 fps; the script's `FRAMES`,
`COLUMNS` and `FPS` must match `DragonLoadingView`'s `frameCount`, `columns` and `framesPerSecond`. The camera comes
closer to the knot (60% of the difference: the bunched-up body is far smaller than the ring), so the dragon seems to
breathe. The view decodes the sheet once, off the main thread, into frames that share its pixels (~10 MB, kept for
the next loading screen); until then, or without the file, the system spinner turns. With Reduce Motion on, the
dragon rests in its ring. In the ride's space it plays on glass while the ride is built (`RideLoadingView`), as in
the launch window; chapter II's name comes after it, once the ride is built.

## The music

`MusicTrack.playing(story:dragon:)` picks the track: silence on Start; `MusicIntro` (a setar, looped) under the
narrator's pages and the fruit; `MusicPuzzle` (looped) from the soothed dragon's flight to the player until it is
untangled; `MusicFarewell` (once) from the moment it is free through its words and its flight. `GameMusic` plays it
as non-spatial channel audio (−14 dB) and ducks to −26 dB while the dragon rears up. When the track changes the new
one rises from −24 dB in 1.5 s while the old one keeps playing under it, fading to −60 dB over 6 s before it stops.
The fades run in decibels: the old crossfade (both tracks to and from −80 dB over 2 s) left both inaudible for over
a second, and the farewell's own first second is quiet (~−45 dB), so when the dragon was freed the music seemed to
stop and start over. A track asked for again while it is still fading out comes back from where it is instead of
starting over, and the same track asked for again changes nothing. Every track's controller is prepared once its file
is loaded, so starting one in a busy frame (the dragon freed, its page and the darkened room arriving together) only
sets its gain and plays it. A stopped track is not prepared again at once: that opened a stream on the main actor 6 s
after the dragon was called, right as it began to coil into the knot, and stuttered; one asked for again is prepared
then. The island's music closes with its space; the ride's space has its own `GameMusic`, and
`MusicTrack.riding(story:)` picks its track: `MusicRide` (looped) fades in out of the dark arrival and plays through
chapter II and the finale, then `MusicFarewell` comes back under the story's last page. `MusicRide.caf` is 67 s of
"Persian" by Echobrainz (Pixabay, `Assets/Audio/music_ride_persian.mp3`; see `CREDITS.md`), seven of its phrases cut
to loop seamlessly by `Assets/Audio/ride-music/make_ride_music.swift` (usage in its header; Apple Lossless, since AAC
would add a gap at the loop point). The tracks are streamed from their files (`GameAudio.load(streams:)`); the sound effects are
preloaded (`DragonEffects`, `OrchardSounds`).

## Tuning

| Where | Parameter | Effect |
|---|---|---|
| `StoryStep.page` | text | every word of the story |
| `StoryPanelComponent` | `viewerDistance`, `viewerDrop`, `lookAwayAngle`, `driftTolerance` | where the narrator's pages float, when they follow the gaze or a player who stands up / walks |
| `StoryPanelComponent` | `dragonDistance`, `dragonLift`, `responsiveness` | how far and how high the dragon's words glide after the gaze, how fast the narrator's page glides back |
| `DragonImmersiveView` | `.preferredSurroundingsEffect(.dark)` | how dark the room gets (`.semiDark`, `.ultraDark`, `.dim(intensity:)`) |
| `DragonFeast.Settings` | `totalGoal`, `levels` (shares, `pullRadius`, `sway`), `poisonCost`, `failurePause`, `biteRadius`, `count` | how long and how hard chapter II is |
| `DragonFeast.Settings` | `rise`, `streakBonus`, `longestStreakBonus`, `poisonRelief`, `reliefDelay`, `reliefRate`, `swayPeriod` | how fast the sky grows harder, how it eases for a player who struggles |
| `DragonFeast.Settings` | `sicknessDuration`, `restDuration` | how long poison lasts, the dragon's rest |
| `DragonFeast.Settings` | `fireDuration`, `fireCooldown`, `fireRange`, `fireAngle` | how the fire breath plays |
| `DragonRide.Settings` | `fullTurnReach`, `fullClimbRaise`, `fullBoostReach`, `cruiseSpeed`, `boostSpeed` | how the hands steer and how fast it flies |
| `Pinch` | `closing`, `opening` | how close thumb and index hold the horns, how far they let go |
| `ShamsehSky` | `distance`, `elevation`, `angularRadius`, `celebration`, `swell`, `crackTime`, `shatterTime`, `crackGap`, `shardFall` | where the medallion hangs, how big, how it celebrates, how a petal shatters |
| `DragonRideSystem` | `finaleTurn`, `finaleFlight`, `finaleHold`, `epilogueLight` | the finale's timing, the light around the last page |
| `DragonRide.Settings` | `weakSlowdown`, `weakSway` | how a sick dragon (or one whose feast failed) flies |
| `SteeringHold` | `afterSnap`, `longestHold` | how long a snapping hand stops steering |
| `RideScenery` | `sparkRate`, `lanternCount`, `mountainCount` | how much glitter and scenery the sky draws |
| `DragonRideSceneBuilder` | `spareCount` | fruit cloned ahead for each look |
| `make_sky_fruit.py` | `HIDDEN`, `TRIANGLES`, `KEPT` | which parts the sky's fruit leave out, how light they are |
| `SnapDetector.Settings.whileSteering` | `maxWristTravel` | how still the wrist must stay for a snap on the ride |
| `DragonRideSceneBuilder` | `poisonTint`, `poisonGlow` | the poisoned look |
| `DragonEffects` | `fireRate`, `fireEmitter(size:speed:followsMouth:)` | the fire's density and look, shared with the island's roar |
| `DragonSnout` | `frontShare`, `nostrilSpread`, `nostrilDrop`, `inset` | where the smoke and the fire leave the head |
| `ScrollSceneBuilder` | `width` | the scroll's width (0.45 m); its length follows from the page |
| `ScrollRoll` | `openWindow`, `lead`, `coreRadius`, `layerGap`, `wave` | how much paper shows when open (the painting must fit), the silk at the ends, the rolls' thickness, the open paper's wave |
| `StoryScroll` | `openThreshold`, `endThreshold`, `openRate`, `closeRate`, `fadeDuration` | how far to pull before it opens by itself, when Continue appears, how fast it opens, closes and fades |
| `StoryNarration` | `cues`, `scrollStartTime`, `paintingTime` | the subtitles and their times, when the paper starts following the voice and when the painting is in sight |
| `StoryNarrator` | `level`, `fadeOut` | how loud the narrator is, how fast the voice fades on Continue or Skip |
| `GazeFollow` | `distance`, `drop`, `startAngle`, `responsiveness` | how far and how far below the gaze the subtitles float, how big a turn moves them, how fast they follow |
| `ScrollComponent` | `distance`, `rise`, `lookAwayAngle`, `driftTolerance` | where the scroll floats and when it comes back in front of the player |
| `make_scroll_page.swift` | text, `bodySize`, `titleSize`, painting width | the story's words, their size on the page, how much room the painting takes |

## Tests

`StoryTests.swift`:
- `StoryTests`: the five screens in order (and nothing moving the story before Start or during the game),
  `restartScene()` and closing the space going back, which pages dim the room and where they sit, the island
  hidden until after the chapter's title, no placeholder text left;
- `FreeDragonTests`: the free dragon staying in the play area while it speaks (it never flies off by itself),
  and `restartScene()` putting it back around the tree.

`DragonFeastTests.swift`:
- `DragonFeastTests`: the first sky only good fruit, the levels growing harder (a kind of fruit only with its
  stage), each fruit raising the difficulty and more on a streak (each stage's hint once, no pause), the hardest
  sky with the 7th fruit without a slip, the goal ending the feast, poison taking back two fruit, slowing the dragon,
  easing the sky and breaking the streak, help for a player who does not eat, poison leaving nothing eaten failing
  the feast (also with nothing eaten yet), the fruit swinging sideways in a hard sky, bananas costing nothing, only
  good fruit drifting to the mouth, fire burning only the fruit ahead and recharging, a weak dragon flying slower
  without turning the view, the tally on the story, the failed feast's page and Try Again, the finale only once the feast is finished, then the last
  page → `ended`;
- `RideSnapTests`: a snap with the whole hand jerking is not a snap on the ride (it still is for the elixir), the
  snapping hand not steering (and steering again after it), a hand loaded for long steering again;
- `DragonSnoutTests`: nostrils either side of an off-centre snout, the fire from the middle of the opening and
  tilted down, no snout without geometry.

`DragonRideTests.swift`: the flight, both hands moved to a side turning that way, letting go levelling out and a
new hold starting level, the pinch holding through small gaps, a destination flown to whatever the hands.
`ShamsehTests.swift`: the medallion's tiles (8, 10 and 16 folds) convex and turning counter-clockwise, shared edges
drawn once, rays, orbs and dots around the rim, petals coloured by every fruit but bananas and uncoloured when poison
takes fruit back, a petal's shards covering it exactly. `RideShapesTests.swift`: the lantern, the mountains and the specks well formed, the specks and the mountains facing
outwards (their back faces are culled). `RideGlassTests.swift`: the light's path behind the shamseh, the lace's arch over it, the lace
between the shamseh and the painted sky. `ShamsehColourTests.swift`: the petals' colour wheel and gold.

`MusicTrackTests.swift`: silence before Start, the intro under the pages and the fruit, the puzzle from the flight
to the knot, the farewell once the dragon is free (played once), one change at the knot and one when the dragon is
freed (none as it settles into the knot, none as it starts to speak), the ride's track from the arrival to the medallion
(looped), the farewell again under the last page, then silence.

`ScrollRollTests.swift`: the paper keeps its length however it is rolled, the window goes from the page's top to
its end, each roll is a spiral around its rod in front of the window, the closed rolls touch without crossing, the
page sits between the leads the right way up, and every face turns its side.

`StoryScrollTests.swift`: it fades in closed, opens when pulled past a third (closes again if not) or tapped, the
paper follows the hand to the painting (Continue then stays), opened the narrator speaks and the paper follows the
voice to the painting (until the player drags it), finishing rolls it up, stops the voice and fades it, and it can be
skipped even without its page.

`StoryNarrationTests.swift`: the cues follow the voice from the first word to the last (the last stays a moment),
the subtitles spell "Div" as the scroll does, and the paper reaches the painting with the voice.

`GazeFollowTests.swift`: the subtitles float 15° below the gaze, stay still while the player reads, and glide under
the new gaze after a bigger turn.

`GameSettingsTests.swift`: a first launch has the music, the narrator's voice and the hand gestures on and reads in
the headset's language, and the settings are the same at the next launch.

`GameLanguageTests.swift`: the game offers the languages its catalog has words for, each named in its own words,
only Persian from right to left; words are looked up in a locale's language (in English where it has none), and the
story's pages, answers, subtitles and icon names can all be looked up.

`TranslationTests.swift`: the game is told in English, Persian, Italian and German; every sentence of the catalog
has its Persian, Italian and German words with the same numbers in them (Persian digits in Persian); the
hand-tracking request is asked in each language.

`NarrationVoiceTests.swift`: the narrator in every language, each recording timing the same 15 sentences (the
painting with "The tree remembers you") and as long in the app as its times say; each language hears its own
narrator; the voice follows the text until the player chooses it, and is kept.

`GameSpeechTests.swift`: every fruit has its name, a gem and the dragon say their state, and the progress is spoken
once per change (each gem, the elixir, each change of the knot, the dragon free), never on the first look.

`TapPlayTests.swift`: with Play with Taps a tap opens every fruit and peels the banana a strip per tap (nothing with
tracked hands), and taps loosen the knot step by step, gliding, until the dragon is free in about as many taps as
it has crossings (nothing outside the puzzle).

`GameContrastTests.swift`: the usual settings keep the clear glass; Increase Contrast or Reduce Transparency backs
the words, dark enough for white words.

`FinaleLightTests.swift`: the finale's light usually fills the view in under 2 s; dimmed it takes 3.5 s or more and
stays soft; it never dims as the flight goes on.

`GentleRideTests.swift`: with Reduce Motion, pushing the horns never speeds the sky up, a full turn and a full dive
are three quarters as strong, and a turn builds up more slowly; in the feast the aim helps from farther, the fruit
never dodge, and they appear nearer the flight line.

`SoundCaptionTests.swift`: each change of the dragon makes its sound once (the growl as it grows restless, each move
of its fit, the swoop), every sound has its caption, a dragon in view gets no arrow and one out of view is pointed
at, an old caption going away leaves the new one, and captions follow visionOS until the player chooses (a launch
argument's YES or NO read too).

`GameTextScaleTests.swift`: the usual text size leaves the panels as they are, larger text makes them larger up to
the cap (and smaller down to the floor), the system's text stops at the last size within the cap, and past the cap
the subtitles' words keep growing.

`TextFitTests.swift`: every language's words fit where they are shown, measured by SwiftUI in the panels' own fonts
and widths: a page's lines on one line at full size, its title and hint on one line, the subtitles in two.

`AppIconTests.swift`: the stone dragon is the primary icon, every choice is found again from the system's icon
name, and every alternate icon is declared in the app's Info.plist.

## Languages

Every word the player reads is in one string catalog, `Sources/Macrowavers/Resources/Localizable.xcstrings`. Its own
language is English, and the English sentence is the key, so the code reads as before: `Text("Start")`. It has
English, Persian, Italian and German; a language is added by translating the catalog (in Xcode's editor), and the game then
offers it by itself. The hand-tracking request is translated in `InfoPlist.xcstrings`.
visionOS itself is not in Persian: a player reaches it through the game's own Settings.

- **The translations** speak to the player as *tu* / *du*, keep *shamseh* and *Havā-tō dāram* as they are, and avoid
  a gender for the player in Italian (*Erede del re*, *Partiamo? / Andiamo*). The subtitles are the same sentences
  as the narrator's scripts for Pika (`Arte-1/docs/narration-prompts.md`), so a recording in that language matches
  them line for line. Drafts until a native speaker has read them.
- **A new sentence** in English shows in English in every language until it is translated: the catalog marks it
  *new*, and `TranslationTests` fails until it has its Italian and German words.

- **Which language.** By default the headset's: visionOS picks the app's language from the player's own list (and
  lists the app under Settings > Apps once it has more than one). The player can choose another in the game's
  Settings (`GameSettings.textLanguage`, a `GameLanguage`: English, Persian, Italian, German). The **Language**
  section shows only when the catalog has more than one of them (`GameLanguage.offered(from:)`,
  `Bundle.main.localizations`).
- **How a view says it.** `.gameLanguage(_:)` (`GameLanguageEnvironment.swift`) sets the environment's `locale` and
  layout direction (right to left for Persian): on the root of each window, and inside each RealityView attachment.
  `Text("…")`, `Label("…")` and `Button("…")` then look the sentence up by themselves.
- **Text the model holds** (the story's pages and answers in `StoryStep`, the subtitles in `StoryNarration`, the
  icons' names) is a `LocalizedStringResource`, not a `String`: `Text(resource)` shows it, and a view that needs the
  words themselves (the fruit's panel cuts its hint in two lines) asks `locale.words(resource)` with
  `@Environment(\.locale)`. Never `String(localized:locale:)`: that locale only writes the numbers, the words stay
  in the app's language.
- **Numbers** written into a sentence (`"Elixir \(found)/\(needed)"`) follow the language too: Persian digits in
  Persian. Persian panels are laid out right to left, and the fruit's panel cuts a long hint at Persian's comma
  (`،`) as at an English one. In Persian the scroll's subtitles say the same words as the painted page's story would
  if it were repainted: the page still tells the old version (see Known limits).
- **Writing a new sentence** needs nothing more than writing it this way. The compiler lists the sentences the code
  shows (`SWIFT_EMIT_LOC_STRINGS`, `Configs/Base.xcconfig`) and a build in Xcode adds a new one to the catalog and
  marks one the code no longer says as stale. Commit the catalog with the code.
- **Never translated**: the game's name on the launch window (`Text(verbatim:)`) and each language's own name in the
  Language menu.

## Larger Text

The game follows the headset's text size (Larger Text in the visionOS accessibility settings) through
`GameTextScale`: how much the body text grows at the player's size, `text`, and the factor the game's panels grow
by, `panel`, the same held between 0.8 and 1.6.

- **The story's cards** (`StoryPageCard`: the narrator's and the dragon's pages, chapter titles, the tree's hint,
  the fruit's panel) grow as a whole: size, frame, corners, padding and every font by `panel`. Nothing inside
  rewraps and the design team's frame never distorts, so what fits at the usual size fits at every size
  (`TextFitTests` measures there). The card sets its footer's font and hover shape itself.
- **The subtitles** grow the same way up to the cap; past it the box stops growing and the words keep growing
  (`text`) on as many lines as they need.
- **The scroll's hint, the orbit's label, the launch window and the ride's hints** keep the system's own text, which
  grows up to `GameTextScale.largestSize`, the last size within the cap (`gameTextSizeLimit()`), and their boxes grow
  by `panel`.
- The Settings window is a system form and grows with the text by itself.

To try it in the simulator: `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`
(`large` puts it back).

## Sound captions

For players who cannot hear the island dragon, its sounds are captioned (`SoundCaptionView`): "[the dragon growls]"
when it is about to lose its temper (the only warning before a fit), "[the dragon roars]", "[the dragon thrashes]"
and "[the dragon swoops]", in the player's language. A caption floats under the subtitles' place, a little below the
gaze, for 2.5 s; when the dragon was out of view it has an arrow towards it (left, right, or a U-turn for behind,
`CaptionDirection`), as spatial sound tells a hearing player where to look.

- **One rule for sound and caption:** `DragonSoundCue` decides which sound each change of the dragon makes (a move of
  its fit, flying to the player, growing restless). `DragonEffects` plays it, `DragonBodySystem` captions it
  (`UntangleViewModel.heard`), each with its own cue.
- **When:** they follow visionOS's Closed Captions setting (`UIAccessibility.isClosedCaptioningEnabled`) until the
  player turns **Sound Captions** on or off in Settings (`GameSettings.soundCaptions`, nil until then).
- **Not captioned:** the ride's sounds, each already said in words (a banana refused, poison, a new stage, the feast
  lost or won), and the fruit's, which follow the player's own hands in front of them.

## Reduce Motion

On the ride the player sits still while the whole sky moves around them. With Reduce Motion on (the headset's
accessibility setting, read live by `DragonRideView` into `RideStatus.reducesMotion`), the ride is gentler
(`DragonRide.reducesMotion`): no speed boost (always cruising, 3 m/s), turns and dives three quarters as strong
(`Settings.gentleStrength`) and slower to build (`gentleResponsiveness`); the steering is the same. So the late
fruit stay within reach of those turns, the feast helps too (`DragonFeast.Settings.gentleSide`, `gentleExtraPull`):
the fruit appear within 4 m of the flight line instead of 6.5, the aim draws them in from 1.5 m farther, and they
never dodge. (At half-strength turns, tried on the headset, the steering felt hard and fruit were missed.) The finale has
no rush of light streaking at the player, only the light at the medallion's heart brightening, and the feast's words
fade in instead of popping. The dragon's own banking and swaying stay: they move the dragon, never the view. The
title's writing, the ring lights and the loading dragon already stood still with it.

## Dim Flashing Lights

The finale's light, which fills the player's whole view at the medallion's heart, is the game's one flash: usually
it comes up in ~1.4 s at full brightness. With Dim Flashing Lights on (the headset's accessibility setting, read
live by `DragonRideView` into `RideStatus.dimsFlashingLights`) it comes up over ~4 s and stops at 60% (`FinaleLight`);
the story's last page shows in it as usual. The snap hint's shimmer, the elixir's sparks and the dragon's fire were
judged not flashing and stay as they are.

## Contrast

With Increase Contrast or Reduce Transparency on (the headset's accessibility settings, `GameContrast`), the game's
words get a solid dark backing (85% black, as the subtitles'): behind the story cards' clear glass (the design
team's frame stays), behind the feast's words over the sky, and behind the scroll's hints. The hints under the cards
("Tap to continue", the fruit's, the tree's) turn from the see-through secondary style to solid white. With both off
the cards keep their clear glass. The system's own glass panels (the orbit's label, the ride's hint, the loading
panel) are left to the system.

## VoiceOver

The windows and panels are read as they are (their words are text). In the island's space the 3D things the player
acts on say what they are and how they are (`VoiceOverScene`, words from `GameSpeech`, in the player's language): a
fruit (its name; on the tree, closed or open), a gem (inside its fruit, found, in orbit, in the elixir), the dragon
(circling the tree, waiting for the elixir, flying to you, tangled with its crossings, free) and the scroll.
VoiceOver's activate does what a tap does, whatever the hands: a fruit on the tree comes close, the fruit in front
opens (the banana a strip at a time), a gem joins the orbit or brews the elixir, the tangled dragon's knot loosens a
step (`UntangleViewModel.loosenKnot`), the scroll opens. Progress is spoken as it happens (`ProgressAnnouncer`):
each gem found ("Gem 2 of 3"), the elixir ready, each change of the knot ("2 crossings left", also when a fit
tangles it more), the dragon free. On the ride the feast's words are spoken as they appear; steering to the fruit
still needs sight (the autopilot flies without hands).

## Settings

**Settings**, under Start, opens the Settings window with `pushWindow`: it takes the launch window's place, and the
launch window comes back when it closes (**Done**, or the window's close button), so it is never open with the game.
The `Window` scene is suppressed at launch and never restored. Its rows (`SettingsView`, `GameSettings`, kept in
`UserDefaults`, declared in `PrivacyInfo.xcprivacy` with reason CA92.1):

| Setting | Default | What changes |
|---|---|---|
| **Language: Text** | Vision Pro's Language | The language of the pages, hints and subtitles (English, فارسی, Italiano, Deutsch); see [Languages](#languages) |
| **Language: Voice** | Same as the Text | The narrator's language (English, فارسی, Italiano, Deutsch); by default the text's |
| **Music** | on | Off: `GameMusic` plays nothing, on the island and on the ride |
| **Sound Captions** | visionOS's Closed Captions | Captions for the island dragon's sounds; see [Sound captions](#sound-captions) |
| **Narrator's Voice** | on | Off: the scroll's story is not read aloud and the music does not step back; the subtitles show as usual |
| **Play with Taps** | off | On: hand tracking is never started (no permission asked) and taps do what the hands would: a tap on the fruit in front of the player opens it (the banana a strip per tap, `OrchardViewModel.tapFocusedFruit`), a tap on a gem brews the elixir, a tap on the tangled dragon loosens its knot a step (about one tap per crossing; in this mode its body takes taps, not grabs, `UntangleViewModel.loosenKnot`), the dragon flies itself and a tap on the sky breathes fire. The same holds whenever hand tracking is not allowed |
| **App Icon** | Stone Dragon | See [The app icon](#the-app-icon); hidden where alternate icons are not supported (the simulator) |

**About** shows the version and links to the game's pages on its website (`macrowavers.pages.dev`, opened in
Safari; plain rows with an arrow at their end, `WebsiteLink`): the privacy policy (Apple asks for a link inside the app as well as on the App Store), support, and the
credits (the CC BY assets of `CREDITS.md`).

## The app icon

Three icons, picked in the **App Icon** row of the Settings window (`AppIconMenu`, `AppIconChoice`): **Stone Dragon** (the
design team's 3D stone dragon on a dark fill, the default: `AppIcon`), **Red Dragon** (`AppIconRedDragon`) and
**Black Dragon** (the first icon, `AppIconBlackDragon`), both coiled around an orange. The system changes the icon
with `UIApplication.setAlternateIconName` and tells the player; the menu shows only where
`supportsAlternateIcons` is true. The alternates are listed in the build setting
`ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` (the `Macrowavers` target, Debug and Release), so the asset catalog compiles them
into the app and its Info.plist (`CFBundleAlternateIcons`).

Each icon is an Icon Composer document in `Assets/Icon/` (`<name>.icon`), rendered into the three layers of
`<name>.solidimagestack` by `Assets/Icon/make_visionos_icon.swift` (Xcode compiles `.icon` documents for iOS,
macOS and watchOS only): the frontmost layer (the stone dragon's head, the coiled dragon) in front, the other
layers in the middle, and the document's fill behind (`automatic` light, `system-dark` dark). To add one: a new
`.icon`, its render into a new `.solidimagestack`, its name in the build setting and a case in `AppIconChoice`.

## Known limits

- The narrator's pages assume the player is looking roughly ahead when the space opens; they follow the gaze
  only after a 35° look away.
- Above the dragon, the words sit ~0.6 m from a seated player's eyes: font sizes need checking on device.
- The darkened room is the system's effect: how dark it looks depends on the real room's lighting.
- The narration, the subtitles and every other word are in English, Persian, Italian and German.
- The English story and its narration were rewritten (a king for the Shah and a demon for the Black Div, words not
  every player knows; no worms; the curse holds the dragon to the tree). The Persian story on the scroll
  (`Assets/Scroll/make_scroll_page.swift`) follows it, in the same words as the Persian subtitles and the narration's
  Persian script: a change to one goes in all three.
- In the simulator the scroll opens with a click (no hand to pull it) and the paper is dragged with the pointer.
