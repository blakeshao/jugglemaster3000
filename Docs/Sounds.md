# Impact sounds

The material clips in [Artwork/Impacts](../Sources/Kendama/Artwork/Impacts) are short
mixes of [CC0](https://creativecommons.org/publicdomain/zero/1.0/) sounds and added resonance.
Each material filename starts with the Swift material case. The suffix identifies the
contact. `catch` plays when the pieces collide, `ball` when the loose piece
hits the floor and `ken` when the handle hits the floor.

Every contact also plays `hit-synth.wav`, a 205 ms bass kick and FM pluck.
The kick drops to 82 Hz with harmonics at 165 and 247 Hz to carry the
punch on small speakers. The material's initial click gets a separate boost
that decays over 18 ms, leaving room for the synth and bass to come through.
Soft saturation rounds off individual peaks, and a shared limiter with 2 ms
of lookahead controls overlapping hits. The material still plays if the
accent is missing.

The mixes use trimmed, filtered and pitch-adjusted recordings. Export replacements
as mono, 44.1 kHz, 16-bit PCM WAV with the attack at the start and a short fade
at the end. The app prepares the light and firm variations when a skin loads.

## Sources

[Kenney Impact Sounds](https://kenney.nl/assets/impact-sounds) supplies the
floor and body layers from the plank, wood, soft, glass and metal impact sets.
The following recordings are from Freesound.

| Skin | Recordings and authors |
| --- | --- |
| Natural Beech | [木鱼 (mokugyo) by jonopodmore](https://freesound.org/people/jonopodmore/sounds/607215/), [temple blocks by sazanami12](https://freesound.org/people/sazanami12/sounds/863784/), [wooden rods by adharca](https://freesound.org/people/adharca/sounds/275679/) and [wooden blocks by NearTheAtmoshphere](https://freesound.org/people/NearTheAtmoshphere/sounds/676457/) |
| All Black and Stainless Steel | [Metal clanks by rsellick](https://freesound.org/people/rsellick/sounds/545547/), [pan lid by Mish7913](https://freesound.org/people/Mish7913/sounds/741357/) and [metal bowl by Anthousai](https://freesound.org/people/Anthousai/sounds/405665/). The black finish uses lower pitches and shorter rings. |
| Brutalist Concrete | [Cobblestones by jobel0092](https://freesound.org/people/jobel0092/sounds/268055/), [marble coasters by loganzsound](https://freesound.org/people/loganzsound/sounds/875428/) and [hammer on concrete by myfreesoundaccount1998](https://freesound.org/people/myfreesoundaccount1998/sounds/595734/) |
| Angelic White | [Ceramic cups by kikuchiyo](https://freesound.org/people/kikuchiyo/sounds/214193/) and [teapot lid by megashroom](https://freesound.org/people/megashroom/sounds/390342/) over wooden blocks |
| River Pebble | [Marble coasters by loganzsound](https://freesound.org/people/loganzsound/sounds/875428/), cobblestones and wooden blocks |
| Frutiger Aero Jelly | Kenney glass impacts (light 000, 001 and 003, medium 002) with a tuned glass ring and a lower floor impact on drops |
| Silver & Jade | [Marble drop by gamer500](https://freesound.org/people/gamer500/sounds/682661/), marble coasters, metal bowl and metal clanks |
| TV Remote & 中华 | [Pack falling by sdavega](https://freesound.org/people/sdavega/sounds/881640/) and [remote control by Ranne_Madsen](https://freesound.org/people/Ranne_Madsen/sounds/460142/) |
| MacBook & Charger | [Plastic box by Lemato](https://freesound.org/people/Lemato/sounds/697091/), laptop closures by [cupido-1](https://freesound.org/people/cupido-1/sounds/572401/) and [Kukensius](https://freesound.org/people/Kukensius/sounds/320456/), and metal clanks |
