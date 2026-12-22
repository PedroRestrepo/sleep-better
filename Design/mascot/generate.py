import sys, os
OUT = sys.argv[1]
WHITE="#FBF7EF"; CREAM="#EFE6D6"; TAN="#E0AE72"; TAN_D="#C98F52"; PINK="#E9AFA3"; PINK_D="#C98576"
NOSE="#1E1A22"; EYE="#2E1D15"; NIGHT="#171A4A"; LAV="#8C88FF"

def head(asleep, x=0, y=0, s=1.0, tilt=0):
    eyes = (f'''
      <path d="M190 262 Q206 274 222 262" stroke="{EYE}" stroke-width="7" fill="none" stroke-linecap="round"/>
      <path d="M290 262 Q306 274 322 262" stroke="{EYE}" stroke-width="7" fill="none" stroke-linecap="round"/>'''
      if asleep else f'''
      <ellipse cx="206" cy="258" rx="19" ry="20" fill="{EYE}"/>
      <ellipse cx="306" cy="258" rx="19" ry="20" fill="{EYE}"/>
      <circle cx="212" cy="251" r="5.5" fill="white"/>
      <circle cx="312" cy="251" r="5.5" fill="white"/>''')
    return f'''
  <g transform="translate({x} {y}) rotate({tilt} 256 270) scale({s})">
    <!-- broad, soft ears angled outward -->
    <path d="M174 232 C156 204 130 170 112 146 C104 134 110 120 124 122 C164 124 214 146 242 184 Z" fill="{TAN}"/>
    <path d="M178 216 C164 196 146 174 132 156 C158 156 196 172 220 194 Z" fill="{PINK}"/>
    <path d="M 338 232 C 356 204 382 170 400 146 C 408 134 402 120 388 122 C 348 124 298 146 270 184 Z" fill="{TAN}"/>
    <path d="M 334 216 C 348 196 366 174 380 156 C 354 156 316 172 292 194 Z" fill="{PINK}"/>
    <!-- right ear tip flopping forward -->
    <path d="M388 122 C404 120 410 134 398 144 C390 154 376 158 366 156 C376 146 382 134 388 122 Z" fill="{TAN_D}"/>
    <!-- head with scruffy scalloped outline -->
    <path d="M152 266 C148 200 196 164 256 164 C316 164 364 200 360 266
             C358 318 326 356 292 370
             Q290 384 278 380 Q270 394 258 384 Q246 396 236 382 Q222 388 220 372
             C186 356 154 318 152 266 Z" fill="{WHITE}"/>
    <path d="M154 258 Q138 262 146 276 Q134 284 150 292 Q144 304 162 306 L170 280 Z" fill="{WHITE}"/>
    <path d="M358 258 Q374 262 366 276 Q378 284 362 292 Q368 304 350 306 L342 280 Z" fill="{WHITE}"/>
    <path d="M222 172 Q228 152 242 164 Q252 146 262 164 Q276 150 286 172 Z" fill="{WHITE}"/>
    <!-- light tan wash on forehead and ear bases -->
    <path d="M174 226 C182 202 200 186 224 178 C210 196 200 212 194 232 Z" fill="{TAN}" opacity="0.5"/>
    <path d="M338 226 C330 202 312 186 288 178 C302 196 312 212 318 232 Z" fill="{TAN}" opacity="0.5"/>
    <!-- soft scruffy brows -->
    <path d="M182 238 Q194 224 208 232 Q216 224 226 236" stroke="{CREAM}" stroke-width="7" fill="none" stroke-linecap="round"/>
    <path d="M286 236 Q296 224 304 232 Q318 224 330 238" stroke="{CREAM}" stroke-width="7" fill="none" stroke-linecap="round"/>
    {eyes}
    <!-- muzzle + beard -->
    <ellipse cx="256" cy="322" rx="62" ry="46" fill="{CREAM}" opacity="0.5"/>
    <path d="M228 346 Q236 362 246 352 Q256 366 266 352 Q276 362 284 346" stroke="{CREAM}" stroke-width="6" fill="none" stroke-linecap="round"/>
    <!-- nose -->
    <path d="M226 298 C226 282 286 282 286 298 C286 316 270 328 256 328 C242 328 226 316 226 298 Z" fill="{NOSE}"/>
    <ellipse cx="245" cy="293" rx="10" ry="5" fill="white" opacity="0.35"/>
    <path d="M256 328 L256 338 M256 338 Q245 347 236 342 M256 338 Q267 347 276 342" stroke="{NOSE}" stroke-width="5" fill="none" stroke-linecap="round"/>
  </g>'''

def svg(body, bg=True, w=512, h=512, vb="0 0 512 512"):
    back = f'<rect width="100%" height="100%" fill="{NIGHT}"/>' if bg else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{vb}">{back}{body}</svg>'

# Awake portrait: head + shoulders
awake = f'''
  <path d="M120 512 C120 420 170 360 256 360 C342 360 392 420 392 512 Z" fill="{TAN}"/>
  <path d="M200 512 C196 440 220 380 256 376 C292 380 316 440 312 512 Z" fill="{WHITE}"/>
  {head(False)}'''

# Asleep: curled up, head resting on paws, tail wrapped, zzz
asleep = f'''
  <ellipse cx="270" cy="440" rx="200" ry="20" fill="black" opacity="0.18"/>
  <!-- curled body -->
  <path d="M110 380 C100 290 180 236 290 240 C400 244 466 300 458 380 C452 420 414 440 350 440 L180 440 C134 440 114 418 110 380 Z" fill="{TAN}"/>
  <path d="M350 290 C400 296 436 330 442 372" stroke="{TAN_D}" stroke-width="8" fill="none" stroke-linecap="round" opacity="0.45"/>
  <!-- front paws -->
  <ellipse cx="214" cy="428" rx="58" ry="20" fill="{WHITE}"/>
  <ellipse cx="300" cy="430" rx="46" ry="18" fill="{WHITE}"/>
  <!-- tail curled round the front, white tip -->
  <path d="M446 352 C480 410 452 458 388 456 C356 455 344 444 356 434 C398 440 430 420 424 370 Z" fill="{TAN}"/>
  <path d="M382 456 C356 456 342 446 354 434 C364 430 378 434 392 438 Z" fill="{WHITE}"/>
  {head(True, x=-6, y=100, s=0.70, tilt=-10)}
  <g fill="{LAV}" font-family="Avenir Next, Helvetica, Arial" font-weight="800">
    <text x="330" y="196" font-size="54">z</text>
    <text x="378" y="150" font-size="40" opacity="0.8">z</text>
    <text x="414" y="114" font-size="28" opacity="0.6">z</text>
  </g>'''

for name, body in [("lupita-awake", awake), ("lupita-asleep", asleep)]:
    open(os.path.join(OUT, name + ".svg"), "w").write(svg(body, bg=False))
    open(f"/private/tmp/claude-501/s/510638901193/scratchpad/{name}-preview.svg", "w").write(svg(body, bg=True))
