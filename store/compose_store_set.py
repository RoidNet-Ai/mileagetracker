#!/usr/bin/env python3
"""Compose the store sets from the real captures in store/shots.

    python3 store/compose_store_set.py

Writes, per locale:
  store/out/<locale>/apple-iphone/NN.png   1320x2868
  store/out/<locale>/header.png            3840x1646
  store/out/<locale>/search.png            3840x2560

Captions are written in each language, never machine-translated, and carry no
free, price or discount wording.
"""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "store/shots")
OUT = os.path.join(ROOT, "store/out")

F_LATIN_B = os.path.join(ROOT, "assets/fonts/noto/NotoSans-Bold.ttf")
F_LATIN_R = os.path.join(ROOT, "assets/fonts/noto/NotoSans-Regular.ttf")
F_AR_B = os.path.join(ROOT, "assets/fonts/almarai/Almarai-ExtraBold.ttf")
F_AR_R = os.path.join(ROOT, "assets/fonts/almarai/Almarai-Regular.ttf")

LOCALES = {
    "en-US": ("Mileage Tracker", "ltr", "en"),
    "ar-SA": ("عداد المسافات", "rtl", "ar"),
    "tr-TR": ("Kilometre Takibi", "ltr", "tr"),
    "de-DE": ("Fahrtenbuch", "ltr", "de"),
}

CAPTIONS = {
    "01": {
        "en-US": ("Log a trip in two taps", "Start when you set off, stop when you park"),
        "ar-SA": ("سجّل الرحلة بلمستين", "ابدأ عند الانطلاق وأوقف عند الوصول"),
        "tr-TR": ("İki dokunuşta sefer kaydı", "Yola çıkınca başlat, park edince durdur"),
        "de-DE": ("Fahrt in zwei Tipps erfassen", "Start beim Losfahren, Stopp beim Parken"),
    },
    "02": {
        "en-US": ("Every trip in one log", "Distance, client and purpose"),
        "ar-SA": ("كل رحلة في سجل واحد", "المسافة والعميل والغرض"),
        "tr-TR": ("Bütün seferler tek kayıtta", "Mesafe, müşteri ve amaç"),
        "de-DE": ("Alle Fahrten in einem Log", "Strecke, Kunde und Zweck"),
    },
    "03": {
        "en-US": ("Fix a trip in seconds", "Purpose, distance and a photo of the odometer"),
        "ar-SA": ("صحّح الرحلة في ثوانٍ", "الغرض والمسافة وصورة العداد"),
        "tr-TR": ("Seferi saniyeler içinde düzelt", "Amaç, mesafe ve kilometre fotoğrafı"),
        "de-DE": ("Fahrt in Sekunden korrigieren", "Zweck, Strecke und Tacho-Foto"),
    },
    "04": {
        "en-US": ("Every rate, traced", "Read from the tax office that publishes it"),
        "ar-SA": ("كل سعر موثّق", "مقروء من الجهة الضريبية التي تنشره"),
        "tr-TR": ("Her oran belgeli", "Yayınlayan vergi dairesinden okunur"),
        "de-DE": ("Jeder Satz belegt", "Gelesen beim Finanzamt, das ihn veröffentlicht"),
    },
    "05": {
        "en-US": ("The rule behind the rate", "Quoted as written, with the source"),
        "ar-SA": ("القاعدة خلف السعر", "منقولة كما هي مع مصدرها"),
        "tr-TR": ("Oranın arkasındaki kural", "Yazıldığı gibi, kaynağıyla"),
        "de-DE": ("Die Regel hinter dem Satz", "Wörtlich zitiert, mit Quelle"),
    },
    "06": {
        "en-US": ("The source, in the open", "No rate without its citation"),
        "ar-SA": ("المصدر ظاهر", "لا سعر بلا مرجعه"),
        "tr-TR": ("Kaynak açıkta", "Kaynaksız oran yok"),
        "de-DE": ("Die Quelle offen", "Kein Satz ohne Beleg"),
    },
    "07": {
        "en-US": ("A report for any client", "CSV and PDF, any date range"),
        "ar-SA": ("تقرير لأي عميل", "CSV وPDF لأي فترة"),
        "tr-TR": ("Her müşteri için rapor", "Tarih aralığına göre CSV ve PDF"),
        "de-DE": ("Bericht für jeden Kunden", "CSV und PDF für jeden Zeitraum"),
    },
    "08": {
        "en-US": ("One log per vehicle", "Each vehicle keeps its country's rate"),
        "ar-SA": ("سجل لكل مركبة", "كل مركبة بسعر بلدها"),
        "tr-TR": ("Her araç için ayrı kayıt", "Her araç kendi ülkesinin oranıyla"),
        "de-DE": ("Ein Log je Fahrzeug", "Jedes Fahrzeug mit dem Satz seines Landes"),
    },
    "09": {
        "en-US": ("Saved with the odometer", "A photo beside the reading"),
        "ar-SA": ("محفوظة مع العداد", "صورة بجانب القراءة"),
        "tr-TR": ("Kilometreyle birlikte kaydedilir", "Okumanın yanında bir fotoğraf"),
        "de-DE": ("Mit dem Tachostand gespeichert", "Ein Foto neben dem Wert"),
    },
    "10": {
        "en-US": ("Ready when you set off", "One tap starts the clock"),
        "ar-SA": ("جاهز متى انطلقت", "لمسة واحدة تشغّل الساعة"),
        "tr-TR": ("Siz hazır olunca", "Tek dokunuş sayacı başlatır"),
        "de-DE": ("Bereit, wenn Sie losfahren", "Ein Tipp startet die Uhr"),
    },
}

BG_TOP = (18, 34, 44)
BG_BOTTOM = (10, 21, 28)
INK = (255, 255, 255)
INK_SOFT = (198, 214, 220)


def font(path, size):
    return ImageFont.truetype(path, size)


def background(w, h):
    img = Image.new("RGB", (w, h), BG_TOP)
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)], fill=tuple(
            int(BG_TOP[i] + (BG_BOTTOM[i] - BG_TOP[i]) * t) for i in range(3)))
    return img


def draw_text(d, xy, text, f, fill, rtl, lang, anchor="mm"):
    d.text(xy, text, font=f, fill=fill, anchor=anchor,
           direction="rtl" if rtl else "ltr", language=lang)


def wrap(d, text, f, max_w, rtl, lang):
    words = text.split()
    lines, cur = [], ""
    for word in words:
        trial = (cur + " " + word).strip()
        w = d.textlength(trial, font=f, direction="rtl" if rtl else "ltr", language=lang)
        if w <= max_w or not cur:
            cur = trial
        else:
            lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1],
                                           radius=radius, fill=255)
    return mask


def device(img, screen, top, width, bezel):
    w, h = img.size
    x0 = (w - width) // 2
    y0 = top
    radius = int(width * 0.10)
    bez = ImageDraw.Draw(img)
    bez.rounded_rectangle([x0 - bezel, y0 - bezel, x0 + width + bezel, h + radius],
                          radius=radius + bezel, fill=(8, 14, 18))
    inner_h = int(round(width * screen.size[1] / screen.size[0]))
    panel = screen.convert("RGB").resize((width, inner_h), Image.LANCZOS)
    img.paste(panel, (x0, y0), rounded_mask((width, inner_h), radius))


def compose_frame(screen_path, out_path, size, locale, title, sub):
    w, h = size
    name, direction, lang = LOCALES[locale]
    rtl = direction == "rtl"
    bold = F_AR_B if lang == "ar" else F_LATIN_B
    reg = F_AR_R if lang == "ar" else F_LATIN_R

    img = background(w, h)
    d = ImageDraw.Draw(img)

    badge_f = font(bold, int(w * 0.024))
    tw = d.textlength(name, font=badge_f, direction="rtl" if rtl else "ltr", language=lang)
    pad_x, pad_y = int(badge_f.size * 0.9), int(badge_f.size * 0.5)
    bw, bh = int(tw + pad_x * 2), badge_f.size + pad_y * 2
    bx, by = (w - bw) // 2, int(h * 0.035)
    d.rounded_rectangle([bx, by, bx + bw, by + bh], radius=bh // 2,
                        outline=(255, 255, 255, 220), width=max(2, badge_f.size // 14))
    draw_text(d, (w // 2, by + bh // 2), name, badge_f, INK, rtl, lang)

    max_w = int(w * 0.88)
    size_px = int(w * 0.062)
    while size_px > int(w * 0.032):
        f = font(bold, size_px)
        if len(wrap(d, title, f, max_w, rtl, lang)) <= 3:
            break
        size_px -= 2
    f = font(bold, size_px)
    y = int(h * 0.095)
    for line in wrap(d, title, f, max_w, rtl, lang):
        draw_text(d, (w // 2, y), line, f, INK, rtl, lang, anchor="ma")
        y += int(size_px * 1.16)

    sub_f = font(reg, int(w * 0.028))
    sub_y = y + int(h * 0.006)
    for line in wrap(d, sub, sub_f, max_w, rtl, lang)[:2]:
        draw_text(d, (w // 2, sub_y), line, sub_f, INK_SOFT, rtl, lang, anchor="ma")
        sub_y += int(sub_f.size * 1.3)

    screen = Image.open(screen_path)
    gap = int(h * 0.030)
    device_top = max(int(h * 0.235), sub_y + gap)
    bottom_margin = int(h * 0.020)
    avail_h = h - device_top - bottom_margin
    fit_w = int(avail_h * screen.size[0] / screen.size[1])
    device(img, screen, device_top, min(int(w * 0.80), fit_w), int(w * 0.012))
    img.convert("RGB").save(out_path, "PNG")


def compose_banner(screen_paths, out_path, size, locale, title, sub):
    w, h = size
    name, direction, lang = LOCALES[locale]
    rtl = direction == "rtl"
    bold = F_AR_B if lang == "ar" else F_LATIN_B
    reg = F_AR_R if lang == "ar" else F_LATIN_R
    img = background(w, h)
    d = ImageDraw.Draw(img)

    text_w = int(w * 0.42)
    left = int(w * 0.06) if not rtl else int(w * 0.94)
    anchor = "la" if not rtl else "ra"

    badge_f = font(bold, int(w * 0.013))
    tw = d.textlength(name, font=badge_f, direction="rtl" if rtl else "ltr", language=lang)
    pad_x, pad_y = int(badge_f.size * 0.9), int(badge_f.size * 0.5)
    bx = left if not rtl else left - tw - pad_x * 2
    d.rounded_rectangle([bx, int(h * 0.14), bx + tw + pad_x * 2,
                         int(h * 0.14) + badge_f.size + pad_y * 2],
                        radius=(badge_f.size + pad_y * 2) // 2,
                        outline=(255, 255, 255, 220), width=max(3, badge_f.size // 12))
    draw_text(d, (bx + (tw + pad_x * 2) / 2, int(h * 0.14) + (badge_f.size + pad_y * 2) / 2),
              name, badge_f, INK, rtl, lang)

    size_px = int(w * 0.040)
    while size_px > int(w * 0.018):
        f = font(bold, size_px)
        if len(wrap(d, title, f, text_w, rtl, lang)) <= 3:
            break
        size_px -= 3
    f = font(bold, size_px)
    y = int(h * 0.30)
    for line in wrap(d, title, f, text_w, rtl, lang):
        draw_text(d, (left, y), line, f, INK, rtl, lang, anchor=anchor)
        y += int(size_px * 1.16)

    sub_f = font(reg, int(w * 0.018))
    sub_y = y + int(h * 0.02)
    for line in wrap(d, sub, sub_f, text_w, rtl, lang)[:2]:
        draw_text(d, (left, sub_y), line, sub_f, INK_SOFT, rtl, lang, anchor=anchor)
        sub_y += int(sub_f.size * 1.3)

    # Screens on the other side, clear of the text ink and whole: a banner
    # that slices a screen through its text is the defect this set is avoiding.
    screen_h = int(h * 0.86)
    screen_w = int(screen_h * 1320 / 2868)
    gap = int(w * 0.02)
    xs = [int(w * 0.50) + gap, int(w * 0.50) + gap + screen_w + gap]
    if rtl:
        ink_left = left - int(d.textlength(title, font=f, direction="rtl", language=lang)) if False else None
        xs = [int(w * 0.50) - gap - screen_w, int(w * 0.50) - gap - screen_w - gap - screen_w]
    for path, x in zip(screen_paths, xs):
        screen = Image.open(path)
        inner_h = int(round(screen_w * screen.size[1] / screen.size[0]))
        top = int((h - inner_h) / 2)
        radius = int(screen_w * 0.09)
        d.rounded_rectangle([x - int(w * 0.008), top - int(w * 0.008),
                             x + screen_w + int(w * 0.008), top + inner_h + int(w * 0.008)],
                            radius=radius + int(w * 0.008), fill=(8, 14, 18))
        panel = screen.convert("RGB").resize((screen_w, inner_h), Image.LANCZOS)
        img.paste(panel, (x, top), rounded_mask((screen_w, inner_h), radius))

    img.convert("RGB").save(out_path, "PNG")


def main():
    for locale in LOCALES:
        raw = os.path.join(SHOTS, locale, "iphone")
        if not os.path.isdir(raw):
            print(f"skip {locale}: no captures")
            continue
        out_dir = os.path.join(OUT, locale, "apple-iphone")
        os.makedirs(out_dir, exist_ok=True)
        made = 0
        for i, source in enumerate(sorted(CAPTIONS), start=1):
            path = os.path.join(raw, f"{source}.png")
            if not os.path.exists(path):
                print(f"skip {locale} {source}: no capture")
                continue
            title, sub = CAPTIONS[source][locale]
            compose_frame(path, os.path.join(out_dir, f"{i:02d}.png"),
                          (1320, 2868), locale, title, sub)
            made += 1
        first = CAPTIONS["01"][locale]
        header_screens = [os.path.join(raw, "01.png"), os.path.join(raw, "02.png")]
        if all(os.path.exists(p) for p in header_screens):
            compose_banner(header_screens, os.path.join(OUT, locale, "header.png"),
                           (3840, 1646), locale, first[0], first[1])
            compose_banner(header_screens, os.path.join(OUT, locale, "search.png"),
                           (3840, 2560), locale, first[0], first[1])
        print(f"{locale}: {made} frames")


if __name__ == "__main__":
    main()
