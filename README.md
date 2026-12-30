# JuggleMaster3000

A kendama that lives on your Mac's desktop. It stands on top of the Dock, you pick it
up with the mouse, and play by hand or with keyboard-assisted tricks.

![The app icon](Docs/icon.png)

## Install

Needs macOS 14 or later, on Apple silicon or Intel. Paste this into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/blakeshao/jugglemaster3000/main/install.sh | bash
```

It downloads the latest release into `/Applications` and opens it. Run the same command again to update.

**Or download it yourself:** get `JuggleMaster3000.zip` from the
[latest release](https://github.com/blakeshao/jugglemaster3000/releases/latest), unzip it, and drag
**JuggleMaster3000** into Applications. The app isn't notarized yet, so the first time you open it macOS
says it can't verify the developer. Click **Done**, then open **System Settings → Privacy &
Security**, scroll down, and click **Open Anyway**. You only have to do this once.

## Build and run

Needs macOS 14+ and the Swift toolchain (Xcode or just the Command Line Tools).

```sh
./Scripts/build-app.sh      # → build/JuggleMaster3000.app
open build/JuggleMaster3000.app
```

It has no Dock icon; look for the small kendama in the menu bar (that is also where Quit is).

## Skins

Right-click the toy or open the menu bar icon and choose **Skin**. JuggleMaster3000
remembers your selection. **Natural Beech** is the default.

- **All Black** pairs a blackened metal cross with a crowned mask in relief
  on the ball. Engraved scrollwork runs along the arms of the cross, with
  pointed Gothic panels down the grip.
- **Angelic White** pairs a pearl-white cross with an eight-pointed morning
  star on the ball. Engraved feathers and beaded borders accent the flared
  ends of the cross.
- **Stainless Steel** has a seamless joint between the cups and handle. The
  slim grip widens gradually toward the base, with a brushed finish throughout.
- **Brutalist Concrete** pairs a chamfered block with a square grip, stepped base,
  square cups and a faceted spike.
- **River Pebble** pairs a speckled, asymmetrical stone with two rectangular
  strips of birch plywood joined in a flush cross.
- **Frutiger Aero Jelly** has a seamless translucent ken that fades from ice
  blue to pale lavender. The air bubbles inside the ball move with it as you play.
- **Silver & Jade** seats a small polished green bead on a domed lid over a
  brushed silver vessel.
- **TV Remote & 中华** balances a red soft pack with a blue seal on a tapered
  silver remote with raised controls. The hidden cord still limits the reach
  of a throw.
- **MacBook & Charger** balances a white power adapter on the short edge
  of a closed silver notebook. A flexible charging cable follows the swing
  of the simulated rope and stays attached to both plugs.

Picking follows the visible shapes, including the corners of the concrete
block and the tapered top of the pebble. The remote and notebook use solid
collision outlines through catches, turns, and drops. The pack and charger
can rock on a corner, settle flat or tip off either edge. Silver & Jade
gives both side cups a wider approach and a softer bounce. All finishes
share the same weights.

## 3D model

[Art/Kendama.blend](Art/Kendama.blend) contains the editable model, procedural wood
materials, wrapped cord and studio lighting. Press F12 in Blender to render the portrait.
Metal draws the exported handle, crosspiece, drilled ball and moving tubular cord
in real time. The shader in `Sources/Kendama/Artwork/Kendama.metal` gives each part
its own grain direction and keeps the lights fixed as the toy rotates.

The meshes are included, so building and playing don't require Blender. After
editing geometry, export the meshes from the repository root with Blender 5.3 and rebuild.
The wood model exporter reads Ken, Sarado and Tama from the scene. The concrete
and steel exporters generate their own shapes. The steel exporter also generates
the seamless jelly ken with the `--jelly` flag. Both finishes share the round
Tama mesh. The toy exporters treat one Blender unit as 1 mm.

[Art/Crowd.blend](Art/Crowd.blend) contains both 3D casts. Scrub frames 1–24
to see the pose library. Each character's children use local coordinates in
spectator grid units. Edit their linked meshes, material viewport colors or
transform keyframes, then run the crowd exporter below. The game controls
pose timing. Running `Scripts/crowd/build.py` in Blender regenerates the
entire scene from scratch and replaces manual edits.

Both engraved finishes share the beveled cross and faceted spike from
`Scripts/export-cross.py`. To change the ornament, edit `Scripts/engrave.py`. Run it
after exporting the round Tama to rebuild both raised ball meshes and their
relief maps. The pebble and jade exporters also use the round Tama as their
starting point. The engraving script requires Python 3.11+, NumPy and SciPy.
The shader maps `Remote.png` across the curved faceplate and individual
keycaps. It uses `Chunghwa.png` for the pack's front and folded top.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b Art/Kendama.blend --python-exit-code 1 -P Scripts/export-model.py
/Applications/Blender.app/Contents/MacOS/Blender -b Art/Crowd.blend --python-exit-code 1 -P Scripts/export-crowd.py
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Scripts/export-block.py
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Scripts/export-cross.py
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Scripts/export-steel.py
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Scripts/export-steel.py -- --jelly
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Scripts/export-pebble.py
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Scripts/export-objects.py
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P Scripts/export-macbook.py
python3 Scripts/engrave.py
./Scripts/build-app.sh
```

## Playing

On first launch, follow the interactive tutorial beside the toy. Click the
handle once and move it toward the middle of the screen. Practice throws
run in slow motion. Follow the keys from left to right. Each one lights up
when pressed. For side cups, move the pointer to the blue ring until
it turns green. Each catch lesson advances when you land the trick.
After Juggle, the card closes and you can keep playing.
If you play with the TV Remote or MacBook, practice uses Natural Beech
so you can see the cups and spike. Your skin returns when you finish.

Press **R** to retry, **Return** to skip a step or **Esc** to end the
tutorial while holding the toy. You can also click **Skip** before pickup.
To play it again, right-click the toy or open the menu bar icon and choose
**Start Tutorial**.

Right-click the toy to open the standard macOS shortcut menu.
Choose **How to Play** from this menu or the menu bar for
a quick control reference and a catalogue of 19 skills. **Getting started**
demonstrates pickup, pops, a yank, a flip, cup catches, grip changes, mouse
controls, reset and release. Follow the captions and highlighted controls.
Press **S** near the peak of a pop to yank the ball onto the spike.
Pick a skill to watch
the 3D demo and follow the highlighted keys. Pause, replay, or switch between
half speed and normal speed. The guide uses a separate Natural Beech kendama
so you can practice alongside it. With Reduce Motion on, press Play to start.

| | |
|---|---|
| **Drag** the ken or the ball | pick it up; let go to drop or throw it |
| **Click** once | pick it up and keep hold with the button up; click again to let go |
| **Option-drag** the toy | orbit the camera, then release to keep that view |
| **W** | hold to charge, release to pop. A hanging ball gets a single upward push |
| **S** | yank during a W pop with the handle upright |
| **R** while holding | reset upright in hand with the ball on the spike and clear any charge or trick |
| **Space** / **Shift-Space** | spin the ken in place forward / backward |
| **A** / **D** | turn 90° counter-clockwise / clockwise, or pick left / right for the bird. In a ball-grip pop, turn the airborne ken |
| **Shift-A** / **Shift-D** | turn 45° |
| **Q** | flip the seated kendama, switch grips when loose, or juggle midair |
| **E** | select the bird with spike up, a handle stall with a side cup up, or airplane in ball grip. Tap again to cancel |
| **F** | strike during the orange part of the meter |
| **X** | cushion the landing in green, helping hold a stall or lighthouse |
| **Scroll** while holding | turn your wrist smoothly |
| **Shift-W** / **Shift-S** | move the hand 45 mm away / closer along the depth axis |
| **Shift-scroll** | adjust hand depth in smaller steps |
| **Right-click → Stand It Up Here** | restore the standing pose and automatic depth |
| **Right-click** the toy | stand up, skin, crowd style, size, trail color, sound, tutorial, help and quit |

### Combos

A grayscale burst pops up beside your hand on the first move and shakes
each time the count goes up. With Reduce Motion enabled, it stays still.
Try **W → Space → Space** and land on the spike. You'll see
**3× COMBO!** above **Double Ken Flip → Spike**. Shift-Space counts as a
Reverse Ken Flip. Repeated moves get Double, Triple, Quadruple, then 5× and up.

Right-click the toy or use the menu bar to choose **Crowd Style**. **Colored Dots**
adds a soft glow to the original spectators. **Frutiger Aero** uses richly colored
crystal with a hint of transparency and bright reflections. **Brutalist Blocks**
builds each spectator from offset gray concrete slabs and open frames. Metal
renders both Blender casts and caches each pose for playback. **Black & White Pixels** uses crisp
monochrome silhouettes.
JuggleMaster3000 saves the crowd choice separately from the toy skin.

Every ten moves, another group of spectators rushes in from
the sides, leaving the center clear for the kendama. The lower rows fan out
from the samurai down to the dogs just below the base cup. The angels flank
the ball and the dragon circles above it. As new groups arrive, the spectators
keep the same scale and the combo and timing bar stay beside your hand.
Each spectator has a distinct routine at 12 frames per second. All four
styles share the same cast and timing.

| Combo | New arrivals |
| --- | --- |
| 10× | Six dogs bark, roll over, pounce, hop, sniff and beg |
| 20× | Five bored schoolkids blow gum bubbles, yawn, juggle a football, doze and play a handheld game |
| 30× | Five drunken salarymen clap, high-kick, spill beer, fall over, sing karaoke and swing a briefcase |
| 40× | Four baseball cheerleaders wave pom-poms, kick and jump into splits |
| 50× | Three geishas dance with fans |
| 60× | Three samurai draw and swing their swords |
| 70× | Gundam and Zaku trade cyan and pink laser fire |
| 80× | Six angels swoop overhead and exchange volleys of arrows |
| 90× | The Buddha and Donald Trump portraits fade in together behind the robots, reaching half opacity in 0.75 seconds |
| 100× | A fire-breathing dragon circles overhead every two seconds |

When the chain ends, the crowd hops off to both sides and the flyers swoop away.
With Reduce Motion enabled, spectators stay still and clear immediately.

At **2×**, the ken and ball each leave a trail of glowing pluses,
circles, squares and triangles.
The ken's trail follows the base cup through flips and reversals.
The shapes scatter outward and fall, each blinking fully on and off.
At **5×**, a smooth light trail appears behind the particles on each piece.
The trails start sparse and grow denser, longer and brighter with each
combo. At **12×** they reach half strength, with a symbol every 5 mm.
The smooth glow fades gradually even when the combo ends.

Successful landings scatter the same glowing shapes from the contact point.
They blink on and off as they spread out and fall. The burst grows from
8 sparks on the first landing to 26 at **12×** and 37 at **24×**.
The camera kick builds with the combo too. Strikes, handoffs and ground
bounces stay dark.

Choose **Trail Color** from the right-click menu or the menu bar
to change the trail, symbols and landing sparks together. Choose **Ink**
for a light desktop, **White** for the original glow, or **Custom…** to
pick any color. JuggleMaster3000 remembers your choice.

Keep popping to extend the chain. The readout shows the last three move
names and counts the full combo. A missed pop, release, reset or 2.5 seconds
of inactivity ends the chain.

### Keyboard tricks

Click the handle once and move it to the middle of the screen, leaving room above
and below. Starting from the upright spike, press the keys in order. Turn
while the ball rises and move the hand to line up the catch. The timing strip
follows the hand during a seated pop. Press **S** in purple to yank
(32–64% of the pop), **F** in orange to strike (50–72%) or **X**
in green to soften the landing (from 83%).

| Trick | Keys |
|---|---|
| Ken Flip into Big Cup | W → Space → D → slide left under the ball |
| Double Ken Flip | W → Space → Space |
| Yank Spike | W → S near the peak |
| Bird | W → E. Add A for the left rim or D for the right |
| Handle Stall | W → A or D → E |
| Downspike | W → D → D → line up the inverted spike → F |
| Ken Tap into Lighthouse | Q → W → F → X |
| Lighthouse | Q → W → X |
| Lunar / Small Cup Lunar | Q → W → A / D |
| Juggle to Lunar | W → Q → A |
| Airplane | Q → W → A → A, Q → W → D → D or Q → W → E |
| Ken Flip into Airplane | Q → W → Space → E |
| Juggle to Airplane | W → Q → E |
| Tap into Big Cup | W → D → slide left → F → follow the rebound → X |
| Juggle to Lighthouse | W → Q → X |
| Juggle to Spike | W → Q → Q → X |
| Juggle with a Ken Flip | W → Q → Space → Q → X |

**For ball tricks**, press **Q** with the ball on the spike or in a cup.
The kendama turns upside down as one piece and leaves the ball in your hand.
Tap **W** during the turn to pop the ken as soon as the turn finishes,
or press **Q** again after the turn to flip back to the handle.
From lighthouse or a lunar, **Q** returns the ball to the same cup in handle grip.

**Choose a landing** while charging **W** to launch immediately, or
during the first 72% of the flight. The choice lasts one pop. After **Q**
you can choose the incoming grip’s landing even before the swap finishes.

- **Ball grip (dama)** defaults to lighthouse. Tap **A** for Lunar or
  **D** for Small Cup Lunar. The ken balances sideways on the chosen cup.
  Each tap turns the landing another 90°. Turn twice in the same direction
  for airplane, or tap the opposite key to undo a turn. Four turns bring
  you back to lighthouse. **E** is a shortcut to airplane and a second
  **E** restores lighthouse. Tap **X** in green to soften any catch.
- **Handle grip** uses whichever face is up when you press **E**.
  Tap **E** again to cancel. A clean bird or handle stall holds on its own.
  Tap **X** in green for a softer catch.

| Face up | Default | With E |
|---|---|---|
| Spike | Spike | Bird balances the ball between the spike and the nearer cup rim. Press **A** for left or **D** for right. The ken stays upright. |
| Big or small cup | Cup catch | Handle stall on the rim of the base cup |
| Base cup | Base cup catch | No effect, including while charging **W** |

**For a yank spike**, hold the ken near the middle of the screen with
the ball on the upright spike. Press **R** to set up if needed. Release
**W**, then tap **S** near the peak. The ken pulls down until the string
tightens. Keep the tip under the ball as it snaps back. An early **S**
queues the pull. Pressing **S** while holding **W** releases the charge
and queues the yank in one step.

**Hold W** to fill the charge bar, then release
to launch. It turns mint at full power (0.8 seconds) and stays full until you
release. Dropping the toy cancels the charge.

**To juggle**, start from the spike and release W. Let the ball peak, then
tap **Q** as it falls to toss the ken and catch the ball. Tap Q again as
the ken falls to toss the ball and catch the handle. Each swap restarts
the meter with the same charge. Aim for the cyan line (64–82% of each
flight), about 0.5 seconds after a tap or 0.7 seconds at full charge.
An early Q queues one swap until the incoming piece is falling and any
flip has finished. The queue expires when the cyan line ends.

Each swap starts with a short sideways scoop. The incoming piece falls into
the grip as the other drifts back across the hand. From **2×** onward,
one trail follows the airborne piece and fades as you catch it. Press **Space** while
holding the ball to flip the airborne ken without changing its path. To finish,
skip the next Q and press **X** in green. Holding the ball gives you a
lighthouse, and holding the upright handle gives you a spike. A strike,
bird, handle stall, lunar or airplane commits that flight to its own trick.

**With the ball hanging below the ken**, W adds upward speed and preserves
the ball's swing. Move the hand to meet the ball, or press Q to juggle
as it falls back toward the crosspiece. Here the ball's motion alone
determines the timing. An early Q waits for it to come down.

**From a seated start**, a tap lasts about 0.70 seconds and a full charge
lasts 1.00 second at the default gravity. Turning the ken leaves the peak
unchanged. A timed strike needs contact to bounce the ball. Release **W**
just before landing to queue the next pop with its charge.

**On either kind of W release**, sideways motion puts some roll on the
tama. It carries its spin through the rise. You can flip the ken underneath
without the rotating string hole yanking the ball or adding spin.

For a spike catch, get the tip under the falling ball with the hole pointing
roughly down. Within 55 mm sideways and 140 mm above the seat, the game
helps center the ball and turn the hole toward the tip. If the hole faces
away, the solid side can still bounce off. Cups help from within 45 mm
sideways and 110 mm above the seat at any ball angle. Assistance fades
near the edge of each range and stops at first contact.

For a **downspike**, line up the inverted spike horizontally with
the ball and press **F** in orange. Keep your hand steady. The ken sweeps
around the falling ball, enters the hole from above and rolls upright.
The whole game view, including the timing meter, kicks sideways on
impact and settles after a smaller counter-kick. The desktop and
pointer stay still. Press **X** in green to cushion the landing.
The pose holds for about 33 ms on a regular catch and 67 ms on a
downspike or yank. Misses, Q swaps and deliberate strike rebounds
keep moving. Motion blur clears on impact.
Turn on Reduce Motion in macOS to disable shake, squash, blur, light trails and impact rings.

Turning the wrist or moving sharply breaks the balance of a lunar, bird,
handle stall or cushioned lighthouse.

With the ken in hand, **Space** spins it around its center in 120 ms.
A seated ball falls if you press Space alone. Pop with **W** first to
flip under the ball.

For a depth throw, drag the ken, press **Shift-S** and release the mouse while
the ken is moving toward you. Orbit to a side view to see the separation more
clearly. **W** restores automatic depth.

The basic tricks work the way they do in your hand: hold the ken with a cup up, let the
ball hang still, jerk the ken upward so the ball pops into the air, then get the cup under
it and give a little as it lands. Spike up for *tomeken*: the ball rises hole-down
and you bring the spike up into the hole.

The window is a transparent overlay that is click-through everywhere except directly over
the toy, so it never gets in the way of what is underneath. When nothing is moving the
simulation goes to sleep and uses no CPU.

## Physics panel

For development, launch with `--physics` to open a floating panel of sliders.
They act on the running simulation as you drag and are remembered between launches;
hover a slider for what it does.

| Group | Sliders |
|---|---|
| **String** | length, stiffness, damping, air drag, give |
| **Hand** | grip firmness, wrist firmness, arm smoothing, arm strength, scroll-to-turn |
| **Ball & Wood** | bounce, friction, rolling resistance, swing damping, spin damping, ball weight |
| **World** | gravity, time (slow motion) |

If the ball flies about too much, lower *Arm strength* and raise *Swing damping*; if the
toy trails the pointer more than you like, raise *Arm strength*. If the string looks too
lively, raise its *Damping* and *Stiffness*. *Reset to Defaults* puts everything back.

## What is simulated

Everything runs in SI units at 2000 steps per second with real dimensions and masses
(160 mm / 70 g ken, 60 mm / 72 g tama, 40 cm string). Gravity defaults to 22 m/s² for faster drops.
You can adjust it in **Physics → World → Gravity**.

- **Rigid bodies.** The ken and the ball are free rigid bodies with mass, a centre of
  mass and a moment of inertia computed from their actual lathe-turned shapes — cups
  hollowed out, hole drilled. The hole makes the ball about 0.9 mm bottom-light, which is
  why it hangs hole-down on the string.
- **The hole is real.** The ball's collision shape is a sphere with a bevelled, tapered
  bore cut into it. The spike has to actually go in; it rattles a few degrees once
  seated; the ball will sit on its hole on a flat surface, and a cup rim can catch in it.
- **Cups** are spherical dishes a hair shallower than the ball, so the ball nests,
  rocks, and rolls out when you tip the ken far enough.
- **Contact** is solved with sequential impulses in a soft-step scheme: Coulomb
  friction (the ball picks up spin when it grazes things), restitution for wood on wood,
  and rolling resistance.
- **The string** is a tether between the hole in the sarado and the hole in the top of
  the ball. A damped spring spreads the tug over a few milliseconds when
  the string goes taut. When the ball turns away the string wraps over its surface
  and pulls along the tangent, so a tug also spins the ball. What you see is a
  40-particle chain with a little bending stiffness, a minimum bend radius and internal
  friction — the things that make a real string hang in curves and settle quickly.
- **Your hand** uses a damped spring grip. The arm follows the pointer with
  limits on speed and acceleration. Above Earth gravity the arm, grip and
  string respond faster to keep up with the shorter flight.
- **Losses.** Light taps do not bounce (restitution fades in between 0.06 and 0.45 m/s),
  a rolling ball stops within a metre or so, a spinning ball slows, and a ball swinging
  on the string settles in a few swings — the last standing in for the way a hand
  steadies a swinging weight. Left undamped, a pendulum this size swings for most of a
  minute.
- **Depth.** Mouse-only play assists the upward pass in front of the ken.
  Shift-W, Shift-S or Shift-scroll switches to manual depth until a pop or standing reset.
  Both pieces then move in three axes. Throws retain depth velocity, the tether
  wraps around the ball in space, and contacts use radial sections of the turned
  surfaces.
  Wrist turns and flips rotate about one axis. The slack cord uses a projected
  particle chain with depth interpolated between its ends.
- **Sound.** Each skin has three [recorded impact mixes](Docs/Sounds.md) for
  ball on ken, ball on floor and ken on floor. Frutiger Aero Jelly has a glass
  clink. A bass kick and a short synth pluck accompany each hit.
  Light taps have a softer attack.
  Pitch varies slightly between hits, and speed controls loudness with a minimum
  volume for gentle landings.

## Checking the physics

```sh
swift run -c release kendama-check
```

runs the simulation headless against known answers: pendulum period against the
compound-pendulum formula (within 0.2 %), energy conservation, free fall, restitution,
resting in each cup, landing on the spike at various offsets and tilts, the standing
pose, four tricks played by a scripted hand, string tugs, swing settling and the arm's
limits, keyboard trick sequences, toss-and-flip (ken alone, and ken flips from the spike and the big cup), a calm string (no creases, no whipping while
carried), 60 random drops that must all come to rest, and two minutes of violent random
handling (nothing may tunnel, stretch the string, or blow up).

```sh
build/JuggleMaster3000.app/Contents/MacOS/JuggleMaster3000 --selftest
```

launches the real app and plays with it using synthetic mouse events (grab, drag, scroll,
click-to-hold, drop), checking that the window, hit-testing, frame loop and physics
sliders respond. It does not touch your actual cursor or your saved settings.

`JuggleMaster3000 --snapshot out.png` and `JuggleMaster3000 --filmstrip out.png` render simulated poses and
a short sequence of motion offscreen, for judging the artwork and how the string moves.

`JuggleMaster3000 --views out.png` renders three camera angles and checks that mouse rays
pick the ball and ken from each view.
`JuggleMaster3000 --skins out.png` renders the full-toy finishes side by side and
checks mouse picking at the block corners, steel grip, plywood arms, jade
bead, remote, pack, notebook and adapter.

## Layout

```
Sources/KendamaCore   physics: geometry, collision, solver, string (no AppKit)
Sources/Kendama       the app, Metal renderer, exported meshes, input and sound
Sources/kendama-check headless physics validation
Scripts/build-app.sh  assembles and ad-hoc signs build/JuggleMaster3000.app
```
