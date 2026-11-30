#!/usr/bin/env python3
"""Create metadata/version/1.0.5 from 1.0.4: new What's New (paywall, trial reminder, setup steps) and a promotional text without the Halloween season.

    python3 scripts/m7-metadata.py

Local preparation only; applying to App Store Connect is a separate approved `asc metadata apply`.
Description, keywords and URLs carry over unchanged. Idempotent.
"""
import json
from pathlib import Path

base = Path(__file__).resolve().parent.parent / "metadata/version"
source, target = base / "1.0.4", base / "1.0.5"

# promo (<=170), paywall bullet, setup bullet. The closing "fixes" line is reused from 1.0.4.
T = {
"en-US": ("Wallpapers that actually move. 23 cinematic loops, pixel worlds and your own videos as Live Photos that play when you wake your iPhone.",
  "A new Pro page under a living night sky.", "Three clear steps to put your scene on the Lock Screen, with a shortcut into Photos."),
"ar-SA": ("خلفيات تتحرك فعلًا. 23 حلقة سينمائية وعوالم بكسل وفيديوهاتك كصور Live Photo تتحرك عند إيقاظ iPhone.",
  "صفحة Pro جديدة تحت سماء ليلية نابضة بالحياة.", "ثلاث خطوات واضحة لوضع مشهدك على شاشة القفل، مع اختصار إلى الصور."),
"da": ("Baggrunde, der rent faktisk bevæger sig. 23 filmiske loops, pixelverdener og dine egne videoer som Live Photos, der afspilles, når du vækker din iPhone.",
  "En ny Pro-side under en levende nattehimmel.", "Tre tydelige trin til at få din scene på låseskærmen, med en genvej til Fotos."),
"de-DE": ("Hintergründe, die sich wirklich bewegen. 23 Kino-Loops, Pixelwelten und deine eigenen Videos als Live Photos, die beim Aufwecken deines iPhone abspielen.",
  "Eine neue Pro-Seite unter einem lebendigen Nachthimmel.", "Drei klare Schritte, um deine Szene auf den Sperrbildschirm zu bringen, mit Abkürzung zu Fotos."),
"es-ES": ("Fondos que se mueven de verdad. 23 bucles cinematográficos, mundos pixel y tus propios vídeos como Live Photos que se animan al activar tu iPhone.",
  "Una nueva página Pro bajo un cielo nocturno vivo.", "Tres pasos claros para poner tu escena en la pantalla de bloqueo, con un acceso directo a Fotos."),
"fr-FR": ("Des fonds d’écran qui bougent vraiment. 23 boucles cinématiques, des mondes en pixels et tes vidéos en Live Photos qui s’animent au réveil de ton iPhone.",
  "Une nouvelle page Pro sous un ciel nocturne vivant.", "Trois étapes claires pour placer ta scène sur l’écran verrouillé, avec un raccourci vers Photos."),
"hi": ("वॉलपेपर जो सच में चलते हैं। 23 सिनेमैटिक लूप, पिक्सेल दुनिया और आपके अपने वीडियो Live Photo के रूप में, जो iPhone जगाने पर चलते हैं।",
  "जीवंत रात के आकाश के नीचे नया Pro पेज।", "अपने सीन को लॉक स्क्रीन पर लगाने के तीन साफ़ चरण, Photos के शॉर्टकट के साथ।"),
"id": ("Wallpaper yang benar-benar bergerak. 23 loop sinematik, dunia piksel, dan video Anda sendiri sebagai Live Photo yang diputar saat iPhone dibangunkan.",
  "Halaman Pro baru di bawah langit malam yang hidup.", "Tiga langkah jelas untuk memasang adegan di Layar Kunci, dengan pintasan ke Foto."),
"it": ("Sfondi che si muovono davvero. 23 loop cinematografici, mondi in pixel e i tuoi video come Live Photo che si animano quando riattivi l’iPhone.",
  "Una nuova pagina Pro sotto un cielo notturno vivo.", "Tre passaggi chiari per mettere la scena sulla schermata di blocco, con una scorciatoia per Foto."),
"ja": ("本当に動く壁紙。23本のシネマティックなループ、ピクセルの世界、自分のビデオから作るLive Photos。iPhoneをスリープ解除すると動きます。",
  "生きている夜空の下の新しいProページ。", "シーンをロック画面に設定するための、わかりやすい3ステップ。「写真」へのショートカット付き。"),
"ko": ("진짜로 움직이는 배경화면. 23개의 시네마틱 루프, 픽셀 세계, 내 비디오로 만든 Live Photo가 iPhone을 깨울 때 재생됩니다.",
  "살아 있는 밤하늘 아래의 새로운 Pro 페이지.", "장면을 잠금 화면에 설정하는 명확한 세 단계와 사진 앱 바로가기."),
"nl-NL": ("Achtergronden die echt bewegen. 23 filmische loops, pixelwerelden en je eigen video’s als Live Photos die afspelen als je je iPhone wekt.",
  "Een nieuwe Pro-pagina onder een levende nachthemel.", "Drie duidelijke stappen om je scène op je toegangsscherm te zetten, met een snelkoppeling naar Foto’s."),
"no": ("Bakgrunner som faktisk beveger seg. 23 filmatiske looper, pikselverdener og dine egne videoer som Live Photos som spilles av når du vekker iPhone.",
  "En ny Pro-side under en levende nattehimmel.", "Tre tydelige trinn for å få scenen på låseskjermen, med en snarvei til Bilder."),
"pl": ("Tapety, które naprawdę się ruszają. 23 filmowe pętle, pikselowe światy i Twoje własne wideo jako Live Photo, odtwarzane po wybudzeniu iPhone’a.",
  "Nowa strona Pro pod żywym nocnym niebem.", "Trzy jasne kroki, by ustawić scenę na ekranie blokady, ze skrótem do Zdjęć."),
"pt-BR": ("Papéis de parede que se mexem de verdade. 23 loops cinematográficos, mundos em pixel e seus vídeos como Live Photos que se movem ao despertar o iPhone.",
  "Uma nova página Pro sob um céu noturno vivo.", "Três passos claros para colocar sua cena na Tela Bloqueada, com um atalho para o Fotos."),
"ru": ("Обои, которые правда двигаются. 23 кинематографичные петли, пиксельные миры и ваши видео как Live Photo, оживающие при пробуждении iPhone.",
  "Новая страница Pro под живым ночным небом.", "Три понятных шага, чтобы поставить сцену на экран блокировки, и быстрый переход в «Фото»."),
"sv": ("Bakgrunder som faktiskt rör sig. 23 filmiska loopar, pixelvärldar och dina egna videor som Live Photos som spelas när du väcker din iPhone.",
  "En ny Pro-sida under en levande natthimmel.", "Tre tydliga steg för att lägga din scen på låsskärmen, med en genväg till Bilder."),
"th": ("วอลเปเปอร์ที่เคลื่อนไหวได้จริง ลูปภาพยนตร์ 23 แบบ โลกพิกเซล และวิดีโอของคุณเองในรูปแบบ Live Photo ที่เล่นเมื่อปลุก iPhone",
  "หน้า Pro ใหม่ใต้ท้องฟ้ายามค่ำคืนที่มีชีวิต", "สามขั้นตอนชัดเจนในการตั้งฉากเป็นหน้าจอล็อก พร้อมทางลัดไปยังแอปรูปภาพ"),
"tr": ("Gerçekten hareket eden duvar kâğıtları. 23 sinematik döngü, piksel dünyalar ve kendi videoların; iPhone'unu uyandırınca oynayan Live Photo'lar olarak.",
  "Canlı bir gece gökyüzünün altında yeni Pro sayfası.", "Sahneni kilit ekranına koymak için üç net adım ve Fotoğraflar'a kestirme."),
"vi": ("Hình nền chuyển động thật sự. 23 vòng lặp điện ảnh, thế giới pixel và video của chính bạn dưới dạng Live Photo, chuyển động khi bạn đánh thức iPhone.",
  "Trang Pro mới dưới bầu trời đêm sống động.", "Ba bước rõ ràng để đặt cảnh lên Màn hình khóa, kèm lối tắt đến Ảnh."),
"zh-Hans": ("真正会动的壁纸。23 段电影感循环、像素世界，还能把你自己的视频变成实况照片，唤醒 iPhone 时就会动起来。",
  "全新的 Pro 页面，背景是一片灵动的夜空。", "三个清晰的步骤，把场景设为锁定屏幕，并可一键前往“照片”。"),
"zh-Hant": ("真正會動的桌布。23 段電影感循環、像素世界，還能把你自己的影片變成原況照片，喚醒 iPhone 時就會動起來。",
  "全新的 Pro 頁面，背景是一片靈動的夜空。", "三個清楚的步驟，把場景設為鎖定畫面，並可一鍵前往「照片」。"),
}

# Reminder bullet: the trial reminder the day before a free trial ends.
R = {
"en-US": "If you start a free trial, you get a reminder the day before it ends.",
"ar-SA": "إذا بدأت تجربة مجانية، يصلك تذكير قبل انتهائها بيوم.",
"da": "Starter du en gratis prøveperiode, får du en påmindelse dagen før, den slutter.",
"de-DE": "Startest du eine kostenlose Testphase, erinnern wir dich einen Tag vor dem Ende.",
"es-ES": "Si empiezas una prueba gratuita, recibes un recordatorio el día antes de que termine.",
"fr-FR": "Si tu commences un essai gratuit, tu reçois un rappel la veille de sa fin.",
"hi": "मुफ़्त ट्रायल शुरू करने पर, उसके खत्म होने से एक दिन पहले आपको रिमाइंडर मिलता है।",
"id": "Jika Anda memulai uji coba gratis, Anda mendapat pengingat sehari sebelum berakhir.",
"it": "Se inizi una prova gratuita, ricevi un promemoria il giorno prima della fine.",
"ja": "無料トライアルを始めると、終了の前日にリマインダーが届きます。",
"ko": "무료 체험을 시작하면 끝나기 하루 전에 알림을 받습니다.",
"nl-NL": "Start je een gratis proefperiode, dan krijg je de dag voordat die eindigt een herinnering.",
"no": "Starter du en gratis prøveperiode, får du en påminnelse dagen før den slutter.",
"pl": "Jeśli rozpoczniesz bezpłatny okres próbny, dzień przed jego końcem dostaniesz przypomnienie.",
"pt-BR": "Se você começar um teste gratuito, recebe um lembrete um dia antes de ele terminar.",
"ru": "Если вы начнёте бесплатный пробный период, за день до его окончания придёт напоминание.",
"sv": "Startar du en gratis provperiod får du en påminnelse dagen innan den tar slut.",
"th": "หากคุณเริ่มช่วงทดลองใช้ฟรี คุณจะได้รับการเตือนหนึ่งวันก่อนสิ้นสุด",
"tr": "Ücretsiz deneme başlatırsan, bitmeden bir gün önce bir hatırlatma alırsın.",
"vi": "Nếu bạn bắt đầu dùng thử miễn phí, bạn sẽ nhận lời nhắc một ngày trước khi kết thúc.",
"zh-Hans": "开始免费试用后，你会在试用结束前一天收到提醒。",
"zh-Hant": "開始免費試用後，你會在試用結束前一天收到提醒。",
}

files = {p.stem: p for p in source.glob("*.json")}
assert set(files) == set(T) == set(R), set(files) ^ set(T) ^ set(R)
target.mkdir(exist_ok=True)
for locale, (promo, paywall, setup) in T.items():
    assert len(promo) <= 170, (locale, len(promo))
    data = json.loads(files[locale].read_text())
    fixes = data["whatsNew"].split("\n")[-1]
    data["whatsNew"] = "\n".join([f"• {paywall}", f"• {R[locale]}", f"• {setup}", fixes])
    data["promotionalText"] = promo
    (target / f"{locale}.json").write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
print("prepared", len(T), "locales in", target.relative_to(base.parent.parent))
