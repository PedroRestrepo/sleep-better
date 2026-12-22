"""Frame raw 1320x2868 simulator screenshots with a headline for the App Store.
Usage: python3 frame.py <raw_dir> <out_dir>   (needs rsvg-convert)"""
import base64, subprocess, sys, os
RAW, OUT = sys.argv[1], sys.argv[2]
W, H = 1320, 2868
SHOTS = [
    ("locked",   "Lupita guards your", "phone all night",       "Apps unlock on their own in the morning."),
    ("home",     "Put your phone",     "to bed",                "Pick apps. Tap a tag. Sleep. Keep your streak."),
    ("settings", "Strict or flexible", "your rules",            "Only your NFC tag unlocks early, if you want."),
    ("welcome",  "No subscription.",   "No data collected.",    "Everything stays on your iPhone."),
]
for i, (name, l1, l2, sub) in enumerate(SHOTS, 1):
    img = base64.b64encode(open(os.path.join(RAW, name + ".png"), "rb").read()).decode()
    s = 0.74; sw, sh = W * s, H * s; x = (W - sw) / 2; y = 760
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{W}" height="{H}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0.3" y2="1">
      <stop offset="0" stop-color="#3A3F9E"/><stop offset="0.5" stop-color="#171A4A"/><stop offset="1" stop-color="#0A0B22"/>
    </linearGradient>
    <clipPath id="r"><rect x="{x}" y="{y}" width="{sw}" height="{sh}" rx="96"/></clipPath>
  </defs>
  <rect width="{W}" height="{H}" fill="url(#bg)"/>
  <g font-family="Avenir Next, Helvetica Neue, Helvetica" text-anchor="middle">
    <text x="{W/2}" y="300" font-size="112" font-weight="800" fill="#FFFFFF">{l1}</text>
    <text x="{W/2}" y="430" font-size="112" font-weight="800" fill="#B9B4FF">{l2}</text>
    <text x="{W/2}" y="560" font-size="54" font-weight="500" fill="#FFFFFF" fill-opacity="0.7">{sub}</text>
  </g>
  <rect x="{x-14}" y="{y-14}" width="{sw+28}" height="{sh+28}" rx="110" fill="#000" stroke="#4A4F9E" stroke-width="4"/>
  <image x="{x}" y="{y}" width="{sw}" height="{sh}" clip-path="url(#r)" xlink:href="data:image/png;base64,{img}"/>
</svg>'''
    tmp = os.path.join(OUT, f"_{name}.svg"); open(tmp, "w").write(svg)
    subprocess.run(["rsvg-convert", "-w", str(W), "-h", str(H), tmp, "-o", os.path.join(OUT, f"{i}-{name}.png")], check=True)
    os.remove(tmp)
print("done")
