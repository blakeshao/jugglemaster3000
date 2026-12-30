# JuggleMaster3000

The page in `Website/` uses Satoshi and a silent 60 fps loop. Click or tap
the toy to pause or resume. With Reduce Motion on, the preview waits for a tap.

`combo.mp4` follows a 30-move combo rendered with the app’s `SkillDemo` and
`CharmScene`. The simulation runs at 120 Hz with a 340 mm string. All ten
skins share a continuous trajectory. The silver trail grows with the combo
count and fades after the final spike. The first and last poses use Natural
Beech with the ball on the spike.

## Preview

The page is static. Serve `Website/` with a server that supports video range
requests:

```sh
npx serve -l tcp://127.0.0.1:4173 Website
```

Open [localhost:4173](http://localhost:4173).

## Deploying

The page lives at blakeshao.xyz/jugglemaster3000. It's its own Vercel project,
`kendama`, connected to this repository with Root Directory set to `Website`.
Each push to `main` deploys the page as is. There's no build step.

The personal site's `vercel.json` redirects `/jugglemaster3000` to
`/jugglemaster3000/` and rewrites `/jugglemaster3000/*` to that project. The
trailing slash matters: the page uses relative asset paths.

## Releasing the app

The install command on the page runs `install.sh` from `main`, which downloads
`JuggleMaster3000.zip` from the latest GitHub release. Vercel can't build the macOS app,
so releases are built on a Mac:

```sh
./Scripts/release.sh 1.1
gh release create v1.1 build/JuggleMaster3000.zip --title "JuggleMaster3000 1.1" --generate-notes
```

Merging changes the page; publishing a release changes the app.
