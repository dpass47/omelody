# Omelody product page

The static site is `docs/index.html` and `docs/site.css`; it reuses the
screenshots in `docs/`. It needs no build step, external assets, or analytics.

To preview locally, open `docs/index.html` in a browser, or run
`python3 -m http.server 8000 --directory docs` from the repository root and
visit `http://localhost:8000/`.

## Publish with GitHub Pages

After merging the site into the default branch, open the repository's
**Settings → Pages**, select **Deploy from a branch**, and choose `main` and
`/docs`. Save and wait for GitHub's deployment. The default project URL is
`https://dpass47.github.io/omelody/` when Pages is enabled for this repository.
Enabling Pages makes the page public; the site is not published automatically
by this branch.

## Other static hosts

On Vercel or another static host, connect the repository and set the project
root/output directory to `docs`. There is no build command. All image and
stylesheet paths are relative, so the page works at a project subpath as well
as at a domain root.
