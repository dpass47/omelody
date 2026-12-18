# Omelody product page

The static site is `docs/index.html` and `docs/site.css`; it reuses the
screenshots in `docs/`. It needs no build step, external assets, or analytics.

To preview locally, open `docs/index.html` in a browser, or run
`python3 -m http.server 8000 --directory docs` from the repository root and
visit `http://localhost:8000/`.

## Publish with GitHub Pages

The site is on `main`; GitHub Pages is configured to deploy from `main` and
`/docs`. Check **Settings → Pages** for the current deployment. `docs/CNAME`
specifies the custom domain `omelody.devdante.com`; keep it when updating the
site. The default project URL, when applicable, is
`https://dpass47.github.io/omelody/`. Deployment and DNS status must be
verified separately.

## Other static hosts

On Vercel or another static host, connect the repository and set the project
root/output directory to `docs`. There is no build command. All image and
stylesheet paths are relative, so the page works at a project subpath as well
as at a domain root.
