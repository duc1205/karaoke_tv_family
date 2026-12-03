# App icon and TV banner

Sources for the Android launcher icon and the Android TV banner. The
adaptive icon itself is a vector drawable
(android/app/src/main/res/drawable/ic_launcher_*.xml) drawn with the same
shapes as these SVGs; the PNGs are rendered from them:

```bash
swiftc -O design/icon/render.swift -o /tmp/render   # macOS, uses AppKit's SVG support
R=android/app/src/main/res
for p in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  /tmp/render design/icon/legacy.svg $R/mipmap-${p%%:*}/ic_launcher.png ${p##*:}
done
/tmp/render design/icon/banner.svg $R/drawable-xhdpi/tv_banner.png 640 360
```

- `adaptive.svg`: full 108dp canvas (background + foreground), for previews
- `legacy.svg`: rounded square for launchers older than Android 8
- `banner.svg`: 320x180dp Android TV home screen banner
