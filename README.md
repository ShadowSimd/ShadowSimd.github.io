# Planet Builder Idle website

https://shadowsimd.github.io, in English and French. Every page is made by a
script from one layout and one text file per language: **never edit the `.html`
files outside `src/` by hand**, the script writes over them.

```
dart tool/build.dart            # writes every page and sitemap.xml
dart tool/build.dart --check    # only says whether they are up to date
```

The script stops without writing anything when a text is missing in a language,
a link or picture goes nowhere, or a `{placeholder}` was forgotten. Pushing to
`main` puts the site online.

## Where things are

| What | Where |
| --- | --- |
| The texts | `src/text/en.json`, `src/text/fr.json` (same keys, same order) |
| Numbers, dates, links, videos, lists of planets and versions | `src/site.json` |
| The look of the pages | `src/templates/` (`layout.html` is around all of them) |
| The privacy policy | `src/privacy/en.html`, `src/privacy/fr.html` |
| Colours and sizes | `css/site.css` |

Counts such as `{planetCount}` or `{skillCount}` are written once, in
`src/site.json` (planets and star systems are counted from its list).

## Common changes

- **New version of the game**: add it at the top of `releases` in
  `src/site.json` (a date can be `2026-12` when the day is unknown), and its
  notes under `patchNotes.releases` in each text file.
- **New Short**: add it at the top of `shorts` in `src/site.json`. The home page
  shows the first `homeShorts` ones.
- **New planets**: a star system in `src/site.json`, its texts in each text
  file, and a 480 × 480 picture per planet in `images/planets/`.
- Then change the page's date under `updated` in `src/site.json`, run the
  script, commit and push.

## Adding a language

1. Copy `src/text/en.json` to `src/text/<code>.json` (`es`, `de`…) and translate
   the values, not the keys nor the `{placeholders}`. The `language` part at the
   top says how that language writes dates and numbers.
2. Add the code to `languages` in `src/site.json`.
3. Run the script. The pages land in `/<code>/`, with the language links, the
   sitemap and what search engines need.

The privacy policy is optional: without `src/privacy/<code>.html`, that language
links to the English one. `/privacy/` and `/privacy/fr/` must keep their
addresses, since the game links to them.
