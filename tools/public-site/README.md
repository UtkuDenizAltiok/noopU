# Public website

[Home](https://utkudenizaltiok.github.io/noopU/) · [Generated feedback report](https://utkudenizaltiok.github.io/noopU/report/) · [Engineering audit](https://utkudenizaltiok.github.io/noopU/audit/)

GitHub Pages serves the root of the dedicated [gh-pages branch](https://github.com/UtkuDenizAltiok/noopU/tree/gh-pages)
over HTTPS. Download links stay on the existing GitHub testing release. Public examples
use only a new test fixture, project artwork and published engineering material.
The published example has no form, upload handler or analytics.

## Update

1. From the app checkout use `uv run --script dist/tools/public-site/build.py "$new_directory"`
   with a new empty destination path that does not yet exist. The script uses the
   release version in `project.yml` and the script dependency declared at the top of
   `build.py`. It generates both synthetic reviews from scratch, checks their public
   example marker and emits exactly ten files.
2. Check the generated HTML, JSON, internal and external links, mobile and desktop
   rendering and the complete inventory. Do not copy an existing review, health export,
   ZIP, database, personal screenshots or a working directory to the site.
3. Fetch the current `gh-pages` branch in a separate checkout. Compare the ten
   generated files against it and copy only reviewed changes. Keep the source files
   on `handbook`. Run the usual privacy check, commit the static changes on
   `gh-pages` with the configured GitHub noreply address and push by fast-forward.
   Never use a force push.
4. Check the Pages build status and request the homepage, audit, sample, JSON,
   styles and images over unauthenticated HTTPS. Compare their bytes with the prepared
   site and follow the five public download links. Keep the repository homepage
   pointing at the site.

The private reader is a separate command. It is never an input to the deployment
process. The public example uses the same renderer and a synthetic database in a
fresh temporary directory.
