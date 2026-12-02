# Glass theme picture

The Fire TV app's **Glass** theme reads `glass.json` in this folder every few minutes.
Edit it on github.com (pencil icon) from your laptop, then commit. The TV picks it up within about 5 minutes.

## One picture

```json
{ "title": "Silo", "subtitle": "New episode Friday", "image": "silo.jpg" }
```

- `image`: a file you uploaded to this folder (Add file → Upload files), or any web link starting with `https://`.
- `title`: the big spaced-out words top-left. Leave it `""` for no title.
- `subtitle`: the smaller line under it (optional).
- `logo` (optional): a transparent PNG shown instead of the title text.

## Several pictures that take turns

```json
{
  "rotateMinutes": 30,
  "images": [
    { "image": "silo.jpg", "title": "Silo", "subtitle": "New episode Friday" },
    { "image": "https://example.com/the-bear.jpg", "title": "The Bear" }
  ]
}
```

If `images` has anything in it, `image` is ignored.

## Nothing set

Leave `image` empty and `images` as `[]`: the TV shows your top Jellyfin item instead.

Tip: use a wide picture, ideally 1920×1080 or bigger.
