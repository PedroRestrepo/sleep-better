"""Frame raw 1320x2868 (6.9-inch) simulator screenshots with a headline for the App Store.
Usage: python3 frame.py <raw_dir> <out_dir>   (needs rsvg-convert)"""
import base64, subprocess, sys, os
RAW, OUT = sys.argv[1], sys.argv[2]
W, H = 1320, 2868
SHOTS = [  # (raw file, headline 1, headline 2 in amber, subtitle)
    ("locked",   "Lupita guards your", "phone all night",     "Apps unlock on their own in the morning."),
    ("home",     "Put your phone",     "to bed",              "Tap Lock now, or tap your NFC sticker."),
    ("insights", "See what a guarded", "night is worth",      "Sleep insights from Apple Health, on device."),
    ("morning",  "Wake up to",         "your streak",         "Tap your sticker to start the day."),
    ("settings", "Your bedtime,",      "your rules",          "Wind-down, wake-up alarm, Strict or Flexible."),
]
for i, (name, l1, l2, sub) in enumerate(SHOTS, 1):
    img = base64.b64encode(open(os.path.join(RAW, name + ".png"), "rb").read()).decode()
    s = 0.74; sw, sh = W * s, H * s; x = (W - sw) / 2; y = 760
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{W}" height="{H}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0.3" y2="1">
      <stop offset="0" stop-color="#22204A"/><stop offset="0.5" stop-color="#121228"/><stop offset="1" stop-color="#080A1C"/>
    </linearGradient>
    <radialGradient id="glow"><stop offset="0" stop-color="#F5BA71" stop-opacity="0.16"/><stop offset="1" stop-color="#F5BA71" stop-opacity="0"/></radialGradient>
    <clipPath id="r"><rect x="{x}" y="{y}" width="{sw}" height="{sh}" rx="96"/></clipPath>
  </defs>
  <rect width="{W}" height="{H}" fill="url(#bg)"/>
  <ellipse cx="{W/2}" cy="380" rx="760" ry="380" fill="url(#glow)"/>
  <g text-anchor="middle">
    <text x="{W/2}" y="300" font-family="New York, Georgia, serif" font-size="112" font-weight="600" fill="#FFF6E2">{l1}</text>
    <text x="{W/2}" y="430" font-family="New York, Georgia, serif" font-size="112" font-weight="600" fill="#F5BA71">{l2}</text>
    <text x="{W/2}" y="560" font-family="SF Pro Text, Helvetica Neue, Helvetica" font-size="52" font-weight="500" fill="#FFF6E2" fill-opacity="0.7">{sub}</text>
  </g>
  <rect x="{x-14}" y="{y-14}" width="{sw+28}" height="{sh+28}" rx="110" fill="#000" stroke="#3A3660" stroke-width="4"/>
  <image x="{x}" y="{y}" width="{sw}" height="{sh}" clip-path="url(#r)" xlink:href="data:image/png;base64,{img}"/>
</svg>'''
    tmp = os.path.join(OUT, f"_{name}.svg"); open(tmp, "w").write(svg)
    subprocess.run(["rsvg-convert", "-w", str(W), "-h", str(H), tmp, "-o", os.path.join(OUT, f"{i}-{name}.png")], check=True)
    os.remove(tmp)
print("done")
