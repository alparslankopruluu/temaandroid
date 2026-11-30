#!/usr/bin/env python3
"""Add or update the 1.0.5 post-save setup strings in every locale.

    python3 scripts/add-m7-strings.py && python3 scripts/build-localizations.py
"""
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
LOCALES = ["en", "ar", "da", "de", "es", "fr", "hi", "id", "it", "ja", "ko", "nb", "nl", "pl", "pt-BR", "ru", "sv", "th", "tr", "vi", "zh-Hans", "zh-Hant"]

S = {
"setup.title": {
 "en": "Now put it on your Lock Screen", "ar": "والآن ضعها على شاشة القفل", "da": "Sæt den nu på din låseskærm",
 "de": "Jetzt auf deinen Sperrbildschirm", "es": "Ahora ponlo en tu pantalla de bloqueo", "fr": "Place-le maintenant sur ton écran verrouillé",
 "hi": "अब इसे अपनी लॉक स्क्रीन पर लगाएं", "id": "Sekarang pasang di Layar Kunci Anda", "it": "Ora mettilo sulla schermata di blocco",
 "ja": "ロック画面に設定しよう", "ko": "이제 잠금 화면에 설정하세요", "nb": "Sett den på låseskjermen nå",
 "nl": "Zet hem nu op je toegangsscherm", "pl": "Teraz ustaw ją na ekranie blokady", "pt-BR": "Agora coloque na sua Tela Bloqueada",
 "ru": "Теперь поставьте на экран блокировки", "sv": "Lägg den nu på låsskärmen", "th": "ตั้งเป็นหน้าจอล็อกได้เลย",
 "tr": "Şimdi kilit ekranına koy", "vi": "Giờ hãy đặt lên Màn hình khóa", "zh-Hans": "现在把它设为锁定屏幕", "zh-Hant": "現在把它設為鎖定畫面"},
"setup.step.1": {
 "en": "Open the Live Photo you just saved.", "ar": "افتح صورة Live Photo التي حفظتها للتو.", "da": "Åbn det Live Photo, du lige har gemt.",
 "de": "Öffne das Live Photo, das du gerade gesichert hast.", "es": "Abre la Live Photo que acabas de guardar.", "fr": "Ouvre la Live Photo que tu viens d’enregistrer.",
 "hi": "अभी सहेजा गया Live Photo खोलें।", "id": "Buka Live Photo yang baru Anda simpan.", "it": "Apri la Live Photo che hai appena salvato.",
 "ja": "保存したLive Photosを開きます。", "ko": "방금 저장한 Live Photo를 엽니다.", "nb": "Åpne Live Photo-bildet du nettopp lagret.",
 "nl": "Open de Live Photo die je net hebt bewaard.", "pl": "Otwórz zapisane przed chwilą Live Photo.", "pt-BR": "Abra a Live Photo que você acabou de salvar.",
 "ru": "Откройте Live Photo, которое вы только что сохранили.", "sv": "Öppna den Live Photo du just sparade.", "th": "เปิด Live Photo ที่เพิ่งบันทึก",
 "tr": "Az önce kaydettiğin Live Photo’yu aç.", "vi": "Mở Live Photo bạn vừa lưu.", "zh-Hans": "打开刚刚保存的实况照片。", "zh-Hant": "打開剛剛儲存的原況照片。"},
"setup.step.2": {
 "en": "Tap Share, then Use as Wallpaper.", "ar": "اضغط على «مشاركة» ثم «استخدام كخلفية».", "da": "Tryk på Del og derefter Brug som baggrund.",
 "de": "Tippe auf „Teilen“ und dann auf „Als Hintergrundbild verwenden“.", "es": "Toca Compartir y luego Usar como fondo de pantalla.", "fr": "Touche Partager, puis Utiliser en fond d’écran.",
 "hi": "शेयर पर टैप करें, फिर “वॉलपेपर के रूप में उपयोग करें” चुनें।", "id": "Ketuk Bagikan, lalu Gunakan sebagai Wallpaper.", "it": "Tocca Condividi, poi Usa come sfondo.",
 "ja": "「共有」をタップし、「壁紙に設定」を選びます。", "ko": "공유를 탭한 다음 배경화면으로 사용을 선택합니다.", "nb": "Trykk på Del, og velg Bruk som bakgrunn.",
 "nl": "Tik op Deel en kies Gebruik als achtergrond.", "pl": "Stuknij Udostępnij, a potem Użyj jako tapety.", "pt-BR": "Toque em Compartilhar e depois em Usar como Imagem de Fundo.",
 "ru": "Нажмите «Поделиться», затем «Сделать обоями».", "sv": "Tryck på Dela och välj Använd som bakgrundsbild.", "th": "แตะ แชร์ แล้วเลือก ใช้เป็นภาพพื้นหลัง",
 "tr": "Paylaş’a, ardından Duvar Kâğıdı Olarak Kullan’a dokun.", "vi": "Chạm Chia sẻ, rồi chọn Dùng làm hình nền.", "zh-Hans": "轻点“共享”，然后选择“用作墙纸”。", "zh-Hant": "點一下「分享」，然後選擇「作為背景圖片」。"},
"setup.step.3": {
 "en": "Tap Add. It plays when you wake your iPhone.", "ar": "اضغط على «إضافة». ستتحرك عند إيقاظ iPhone.", "da": "Tryk på Tilføj. Den afspilles, når du vækker din iPhone.",
 "de": "Tippe auf „Hinzufügen“. Es bewegt sich, wenn du dein iPhone aufweckst.", "es": "Toca Añadir. Se anima al activar tu iPhone.", "fr": "Touche Ajouter. Elle s’anime quand tu réveilles ton iPhone.",
 "hi": "जोड़ें पर टैप करें। iPhone जगाने पर यह चलता है।", "id": "Ketuk Tambah. Animasinya berjalan saat iPhone dibangunkan.", "it": "Tocca Aggiungi. Si anima quando riattivi l’iPhone.",
 "ja": "「追加」をタップ。iPhoneをスリープ解除すると動きます。", "ko": "추가를 탭합니다. iPhone을 깨우면 움직입니다.", "nb": "Trykk på Legg til. Den spilles av når du vekker iPhone.",
 "nl": "Tik op Voeg toe. Hij beweegt als je je iPhone wekt.", "pl": "Stuknij Dodaj. Animacja odtworzy się po wybudzeniu iPhone’a.", "pt-BR": "Toque em Adicionar. Ela se move quando você desperta o iPhone.",
 "ru": "Нажмите «Добавить». Обои оживают, когда вы выводите iPhone из сна.", "sv": "Tryck på Lägg till. Den spelas när du väcker din iPhone.", "th": "แตะ เพิ่ม ภาพจะเคลื่อนไหวเมื่อปลุก iPhone",
 "tr": "Ekle’ye dokun. iPhone’unu uyandırdığında oynar.", "vi": "Chạm Thêm. Hình sẽ chuyển động khi bạn đánh thức iPhone.", "zh-Hans": "轻点“添加”。唤醒 iPhone 时它就会动起来。", "zh-Hant": "點一下「加入」。喚醒 iPhone 時它就會動起來。"},
"setup.openPhotos": {
 "en": "Open Photos", "ar": "فتح الصور", "da": "Åbn Fotos", "de": "Fotos öffnen", "es": "Abrir Fotos", "fr": "Ouvrir Photos",
 "hi": "Photos खोलें", "id": "Buka Foto", "it": "Apri Foto", "ja": "「写真」を開く", "ko": "사진 열기", "nb": "Åpne Bilder",
 "nl": "Open Foto’s", "pl": "Otwórz Zdjęcia", "pt-BR": "Abrir Fotos", "ru": "Открыть «Фото»", "sv": "Öppna Bilder", "th": "เปิดแอปรูปภาพ",
 "tr": "Fotoğraflar’ı aç", "vi": "Mở Ảnh", "zh-Hans": "打开“照片”", "zh-Hant": "打開「照片」"},
"setup.fullGuide": {
 "en": "See the full guide", "ar": "عرض الدليل الكامل", "da": "Se hele guiden", "de": "Ganze Anleitung ansehen", "es": "Ver la guía completa", "fr": "Voir le guide complet",
 "hi": "पूरी गाइड देखें", "id": "Lihat panduan lengkap", "it": "Vedi la guida completa", "ja": "くわしい手順を見る", "ko": "전체 가이드 보기", "nb": "Se hele veiledningen",
 "nl": "Bekijk de volledige uitleg", "pl": "Zobacz pełny przewodnik", "pt-BR": "Ver o guia completo", "ru": "Открыть полную инструкцию", "sv": "Visa hela guiden", "th": "ดูคู่มือฉบับเต็ม",
 "tr": "Tüm rehberi gör", "vi": "Xem hướng dẫn đầy đủ", "zh-Hans": "查看完整指南", "zh-Hant": "查看完整指南"},
}

for key, values in S.items():
    missing = set(LOCALES) - set(values)
    if missing: raise SystemExit(f"{key}: missing {sorted(missing)}")
for locale in LOCALES:
    path = root / "localization" / f"{locale}.json"
    data = json.loads(path.read_text())
    for key, values in S.items():
        data[key] = values[locale]
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
print(f"{len(S)} keys x {len(LOCALES)} locales")
