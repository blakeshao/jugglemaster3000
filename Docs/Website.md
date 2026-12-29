# JuggleMaster3000

The page in `Website/` uses Satoshi and a silent 60 fps loop. Click or tap
the toy to pause or resume. With Reduce Motion on, the preview waits for a tap.

`combo.mp4` follows a 30-move combo rendered with the app’s `SkillDemo` and
`CharmScene`. The simulation runs at 120 Hz with a 340 mm string. All ten
skins share a continuous trajectory. The silver trail grows with the combo
count and fades after the final spike. The first and last poses use Natural
Beech with the ball on the spike.

## Preview on a Mac

From the repository root, build the app, package the site, and serve the
output with a static server that supports video range requests.

```sh
UNIVERSAL=1 ./Scripts/build-app.sh
./Scripts/build-site.sh
npx serve -l tcp://127.0.0.1:4173 build/site
```

Open [localhost:4173](http://localhost:4173). The preview command works
on this Mac while the server is running.

## Hosting

Pass the final HTTPS address, including any subdirectory, to the packaging script.

```sh
./Scripts/build-site.sh https://example.com/kendama
```

Serve the contents of `build/site/` at that address. The script packages
`build/Kendama.app` as `Kendama.zip` and points the install command and
installer at the same site. Visitors can download the app without GitHub
access. Rebuild the site when the address or the app changes.

## Deploying to blakeshao.xyz/jugglemaster3000

The site is its own Vercel project, `kendama`. The personal site's
`vercel.json` redirects `/jugglemaster3000` to `/jugglemaster3000/` and
rewrites `/jugglemaster3000/*` to that project. Vercel can't build the macOS
app, so deploys run from a Mac.

```sh
UNIVERSAL=1 ./Scripts/build-app.sh
./Scripts/deploy-site.sh
```

The trailing slash matters: the page uses relative asset paths.
