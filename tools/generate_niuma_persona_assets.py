#!/usr/bin/env python3
from __future__ import annotations

import shutil
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "social" / "persona"


@dataclass(frozen=True)
class PersonaAsset:
    source: str
    slug: str
    animal: str
    label: str
    mood: str


ASSETS = [
    PersonaAsset("1.png", "niu_tired", "小牛", "困到失神", "熬夜打工，眼神已经离线"),
    PersonaAsset("3.png", "niu_dizzy", "小牛", "眼冒金星", "任务太多，CPU 冒烟"),
    PersonaAsset("5.png", "niu_silly", "小牛", "吐舌发疯", "被需求折磨后的快乐崩坏"),
    PersonaAsset("7.png", "niu_drool", "小牛", "加班流口水", "嘴上收到，灵魂出窍"),
    PersonaAsset("8.png", "ma_side_eye", "小马", "冷漠待命", "看淡一切，继续上班"),
    PersonaAsset("4.png", "ma_crash", "小马", "电脑爆炸", "工位突发事故现场"),
    PersonaAsset("2.png", "ma_silly_cap", "小马", "摸鱼发疯", "戴上小帽，精神状态良好"),
    PersonaAsset("6.png", "ma_fullbody_silly", "小马", "全身发疯", "适合做视频结尾贴纸"),
]


def ensure_clean_output() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for child in OUT.iterdir():
        if child.is_dir():
            shutil.rmtree(child)
        else:
            child.unlink()
    (OUT / "png_original").mkdir(parents=True, exist_ok=True)
    (OUT / "png_1024").mkdir(parents=True, exist_ok=True)


def clean_alpha(image: Image.Image) -> Image.Image:
    """Remove nearly transparent edge noise without changing visible artwork."""
    rgba = image.convert("RGBA")
    data = bytearray(rgba.tobytes())
    for idx in range(3, len(data), 4):
        if data[idx] <= 12:
            data[idx] = 0
    return Image.frombytes("RGBA", rgba.size, bytes(data))


def save_upscaled(image: Image.Image, path: Path) -> None:
    canvas_size = 1024
    original = image.convert("RGBA")
    scaled = original.resize((canvas_size, canvas_size), Image.Resampling.LANCZOS)
    scaled.save(path)


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for font_path in (
        "/System/Library/Fonts/Hiragino Sans GB.ttc",
        "/System/Library/Fonts/STHeiti Medium.ttc",
        "/System/Library/Fonts/STHeiti Light.ttc",
    ):
        try:
            return ImageFont.truetype(font_path, size)
        except OSError:
            continue
    return ImageFont.load_default()


def make_contact_sheet() -> None:
    card_w, card_h = 330, 360
    margin_x, margin_y = 54, 72
    sheet_w = margin_x * 2 + card_w * 4
    sheet_h = margin_y * 2 + card_h * 2
    sheet = Image.new("RGBA", (sheet_w, sheet_h), (246, 239, 228, 255))
    draw = ImageDraw.Draw(sheet)
    title_font = load_font(28)
    subtitle_font = load_font(15)
    label_font = load_font(19)
    mood_font = load_font(14)

    draw.text((54, 26), "牛马Claw 真实工位版表情稿", font=title_font, fill=(70, 52, 39, 255))
    draw.text((420, 34), "直接基于 1.png-8.png 原始小牛/小马素材整理", font=subtitle_font, fill=(128, 105, 86, 255))

    for index, asset in enumerate(ASSETS):
        row, col = divmod(index, 4)
        x = margin_x + col * card_w
        y = margin_y + row * card_h

        draw.rounded_rectangle((x, y, x + 286, y + 286), radius=20, fill=(255, 250, 243, 255))
        draw.rounded_rectangle((x, y, x + 286, y + 286), radius=20, outline=(218, 199, 176, 255), width=2)

        im = Image.open(ROOT / asset.source).convert("RGBA")
        im = clean_alpha(im)
        im.thumbnail((260, 260), Image.Resampling.LANCZOS)
        sheet.alpha_composite(im, (x + (286 - im.width) // 2, y + (286 - im.height) // 2))

        draw.text((x + 8, y + 304), f"{asset.animal} · {asset.label}", font=label_font, fill=(70, 52, 39, 255))
        draw.text((x + 8, y + 332), asset.mood, font=mood_font, fill=(128, 105, 86, 255))

    sheet.convert("RGB").save(OUT / "niuma_persona_real_expression_sheet.png", quality=95)


def write_readme() -> None:
    lines = [
        "# 牛马Claw 真实工位版表情资产",
        "",
        "这套资产直接来自项目根目录的 `1.png` 到 `8.png`，保持用户截图里的原始小牛、小马画风、工位、电脑、椅子和工牌构图。",
        "",
        "本脚本只做三件事：复制原始透明 PNG、清理几乎不可见的透明边缘噪点、导出 1024x1024 版本和总览图。没有重新绘制角色。",
        "",
        "## 文件",
        "",
        "- `png_original/*.png`: 原始尺寸透明 PNG，最接近项目原图。",
        "- `png_1024/*.png`: 1024x1024 透明 PNG，适合抖音视频贴纸、头像候选和封面叠图。",
        "- `niuma_persona_real_expression_sheet.png`: 表情总览图。",
        "",
        "## 表情",
        "",
    ]
    for asset in ASSETS:
        lines.append(f"- `{asset.slug}.png`: {asset.animal} / {asset.label} / 来源 `{asset.source}`")
    lines.append("")
    (OUT / "README.md").write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    ensure_clean_output()
    for asset in ASSETS:
        source = ROOT / asset.source
        if not source.exists():
            raise FileNotFoundError(source)
        image = clean_alpha(Image.open(source))
        image.save(OUT / "png_original" / f"{asset.slug}.png")
        save_upscaled(image, OUT / "png_1024" / f"{asset.slug}.png")
    make_contact_sheet()
    write_readme()
    print(f"Wrote real Niuma persona assets to {OUT}")


if __name__ == "__main__":
    main()
