from PIL import Image, ImageDraw, ImageFont
D = "D:/project/simcity-e5e-merge/docs/concepts/f5-economy-20261217/"
names = {"s1": "교역 탭", "s2": "이웃 마을 패널", "s3": "파산"}
font = ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf", 44)
for s, title in names.items():
    imgs = [Image.open(f"{D}{s}-{v}.png").convert("RGB") for v in "ABC"]
    W, H = imgs[0].size
    out = Image.new("RGB", (W, (H + 80) * 3), (20, 43, 55))
    d = ImageDraw.Draw(out)
    for i, (v, im) in enumerate(zip("ABC", imgs)):
        y = i * (H + 80)
        d.text((24, y + 14), f"{title} — {v}안", fill=(237, 244, 245), font=font)
        out.paste(im, (0, y + 80))
    out = out.resize((W * 3 // 4, out.height * 3 // 4), Image.LANCZOS)
    out.save(f"{D}mock/board-{s}.png")
    print("ok", s, out.size)
