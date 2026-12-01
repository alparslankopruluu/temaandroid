#!/usr/bin/env python3
"""Add or update the iOS 1.0.5 integration strings (Discover entries, still setup steps, island action,
Pro benefits) in every locale.

    python3 scripts/add-m7d-strings.py && python3 scripts/build-localizations.py

Setup steps follow the wording of the existing `setup.step.*` keys per language (Apple's own "Add" button
name, the same formal or informal address). "Dynamic Island" stays Apple's name in each language.
"""
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
LOCALES = ["en", "ar", "da", "de", "es", "fr", "hi", "id", "it", "ja", "ko", "nb", "nl", "pl", "pt-BR", "ru", "sv", "th", "tr", "vi", "zh-Hans", "zh-Hant"]

S = {
"discover.tile.wallpapers": {
 "en": "4K Wallpapers", "ar": "خلفيات 4K", "da": "4K-baggrunde", "de": "4K-Hintergründe", "es": "Fondos 4K",
 "fr": "Fonds d’écran 4K", "hi": "4K वॉलपेपर", "id": "Wallpaper 4K", "it": "Sfondi 4K", "ja": "4K壁紙",
 "ko": "4K 배경화면", "nb": "4K-bakgrunner", "nl": "4K-achtergronden", "pl": "Tapety 4K", "pt-BR": "Fundos 4K",
 "ru": "Обои 4K", "sv": "4K-bakgrunder", "th": "ภาพพื้นหลัง 4K", "tr": "4K Duvar Kâğıtları", "vi": "Hình nền 4K",
 "zh-Hans": "4K 墙纸", "zh-Hant": "4K 背景圖片"},
"discover.tile.island": {
 "en": "Dynamic Island", "ar": "Dynamic Island", "da": "Dynamic Island", "de": "Dynamic Island", "es": "Dynamic Island",
 "fr": "Dynamic Island", "hi": "Dynamic Island", "id": "Dynamic Island", "it": "Dynamic Island", "ja": "Dynamic Island",
 "ko": "Dynamic Island", "nb": "Dynamic Island", "nl": "Dynamic Island", "pl": "Dynamic Island", "pt-BR": "Dynamic Island",
 "ru": "Dynamic Island", "sv": "Dynamic Island", "th": "Dynamic Island", "tr": "Dynamic Island", "vi": "Dynamic Island",
 "zh-Hans": "灵动岛", "zh-Hant": "動態島"},
"wall.island.add": {
 "en": "Add Dynamic Island accessory", "ar": "إضافة زينة حول Dynamic Island", "da": "Tilføj Dynamic Island-pynt",
 "de": "Dynamic-Island-Accessoire hinzufügen", "es": "Añadir accesorio para la Dynamic Island",
 "fr": "Ajouter un accessoire Dynamic Island", "hi": "Dynamic Island एक्सेसरी जोड़ें", "id": "Tambah aksesori Dynamic Island",
 "it": "Aggiungi accessorio per la Dynamic Island", "ja": "Dynamic Islandアクセサリを追加", "ko": "Dynamic Island 액세서리 추가",
 "nb": "Legg til Dynamic Island-pynt", "nl": "Dynamic Island-accessoire toevoegen", "pl": "Dodaj ozdobę Dynamic Island",
 "pt-BR": "Adicionar acessório da Dynamic Island", "ru": "Добавить украшение для Dynamic Island",
 "sv": "Lägg till Dynamic Island-dekor", "th": "เพิ่มของตกแต่ง Dynamic Island", "tr": "Dynamic Island süsü ekle",
 "vi": "Thêm phụ kiện Dynamic Island", "zh-Hans": "添加灵动岛装饰", "zh-Hant": "加入動態島裝飾"},
"setup.still.step.1": {
 "en": "Open the photo you just saved.", "ar": "افتح الصورة التي حفظتها للتو.", "da": "Åbn det billede, du lige har gemt.",
 "de": "Öffne das Foto, das du gerade gesichert hast.", "es": "Abre la foto que acabas de guardar.",
 "fr": "Ouvre la photo que tu viens d’enregistrer.", "hi": "अभी सहेजी गई फ़ोटो खोलें।", "id": "Buka foto yang baru Anda simpan.",
 "it": "Apri la foto che hai appena salvato.", "ja": "保存した写真を開きます。", "ko": "방금 저장한 사진을 엽니다.",
 "nb": "Åpne bildet du nettopp lagret.", "nl": "Open de foto die je net hebt bewaard.", "pl": "Otwórz zapisane przed chwilą zdjęcie.",
 "pt-BR": "Abra a foto que você acabou de salvar.", "ru": "Откройте фото, которое вы только что сохранили.",
 "sv": "Öppna bilden du just sparade.", "th": "เปิดรูปภาพที่เพิ่งบันทึก", "tr": "Az önce kaydettiğin fotoğrafı aç.",
 "vi": "Mở ảnh bạn vừa lưu.", "zh-Hans": "打开刚刚保存的照片。", "zh-Hant": "打開剛剛儲存的照片。"},
"setup.still.step.3": {
 "en": "Tap Add. Your new Lock Screen is ready.", "ar": "اضغط على «إضافة». شاشة القفل الجديدة جاهزة.",
 "da": "Tryk på Tilføj. Din nye låseskærm er klar.", "de": "Tippe auf „Hinzufügen“. Dein neuer Sperrbildschirm ist fertig.",
 "es": "Toca Añadir. Tu nueva pantalla bloqueada está lista.", "fr": "Touche Ajouter. Ton nouvel écran verrouillé est prêt.",
 "hi": "जोड़ें पर टैप करें। आपकी नई लॉक स्क्रीन तैयार है।", "id": "Ketuk Tambah. Layar Terkunci baru Anda siap.",
 "it": "Tocca Aggiungi. La nuova schermata di blocco è pronta.", "ja": "「追加」をタップ。新しいロック画面の完成です。",
 "ko": "추가를 탭합니다. 새 잠금 화면이 완성됩니다.", "nb": "Trykk på Legg til. Den nye låseskjermen er klar.",
 "nl": "Tik op Voeg toe. Je nieuwe toegangsscherm is klaar.", "pl": "Stuknij Dodaj. Nowy ekran blokady jest gotowy.",
 "pt-BR": "Toque em Adicionar. Sua nova Tela Bloqueada está pronta.", "ru": "Нажмите «Добавить». Новый экран блокировки готов.",
 "sv": "Tryck på Lägg till. Din nya låsskärm är klar.", "th": "แตะ เพิ่ม หน้าจอล็อคใหม่ของคุณพร้อมแล้ว",
 "tr": "Ekle’ye dokun. Yeni Kilitli Ekranın hazır.", "vi": "Chạm Thêm. Màn hình khóa mới của bạn đã sẵn sàng.",
 "zh-Hans": "轻点“添加”，新的锁定屏幕就设置好了。", "zh-Hant": "點一下「加入」，新的鎖定畫面就設定好了。"},
"pro.benefit.library": {
 "en": "The full 4K library, new wallpapers every day", "ar": "مكتبة 4K كاملة، وخلفيات جديدة كل يوم",
 "da": "Hele 4K-biblioteket med nye baggrunde hver dag", "de": "Die ganze 4K-Bibliothek, jeden Tag neue Hintergründe",
 "es": "Toda la biblioteca 4K, con fondos nuevos cada día", "fr": "Toute la bibliothèque 4K, de nouveaux fonds chaque jour",
 "hi": "पूरी 4K लाइब्रेरी, हर दिन नए वॉलपेपर", "id": "Seluruh pustaka 4K, wallpaper baru setiap hari",
 "it": "Tutta la libreria 4K, con nuovi sfondi ogni giorno", "ja": "4Kライブラリすべて。毎日新しい壁紙",
 "ko": "4K 라이브러리 전체, 매일 새 배경화면", "nb": "Hele 4K-biblioteket, nye bakgrunner hver dag",
 "nl": "De hele 4K-bibliotheek, elke dag nieuwe achtergronden", "pl": "Cała biblioteka 4K, nowe tapety codziennie",
 "pt-BR": "Toda a biblioteca 4K, com fundos novos todo dia", "ru": "Вся библиотека 4K, новые обои каждый день",
 "sv": "Hela 4K-biblioteket, nya bakgrunder varje dag", "th": "คลังภาพ 4K ทั้งหมด มีภาพใหม่ทุกวัน",
 "tr": "4K kütüphanenin tamamı, her gün yeni duvar kâğıtları", "vi": "Toàn bộ thư viện 4K, hình nền mới mỗi ngày",
 "zh-Hans": "完整 4K 墙纸库，每天上新", "zh-Hant": "完整 4K 背景圖片庫，每天上新"},
"pro.benefit.aiStudio": {
 "en": "AI Studio: 20 wallpapers a month", "ar": "AI Studio: ‏20 خلفية شهريًا", "da": "AI Studio: 20 baggrunde om måneden",
 "de": "AI Studio: 20 Hintergründe pro Monat", "es": "AI Studio: 20 fondos al mes", "fr": "AI Studio : 20 fonds d’écran par mois",
 "hi": "AI Studio: हर महीने 20 वॉलपेपर", "id": "AI Studio: 20 wallpaper per bulan", "it": "AI Studio: 20 sfondi al mese",
 "ja": "AI Studio：毎月20枚の壁紙", "ko": "AI Studio: 매월 배경화면 20개", "nb": "AI Studio: 20 bakgrunner i måneden",
 "nl": "AI Studio: 20 achtergronden per maand", "pl": "AI Studio: 20 tapet miesięcznie", "pt-BR": "AI Studio: 20 fundos por mês",
 "ru": "AI Studio: 20 обоев в месяц", "sv": "AI Studio: 20 bakgrunder i månaden", "th": "AI Studio: 20 ภาพต่อเดือน",
 "tr": "AI Studio: Ayda 20 duvar kâğıdı", "vi": "AI Studio: 20 hình nền mỗi tháng", "zh-Hans": "AI Studio：每月 20 张墙纸",
 "zh-Hant": "AI Studio：每月 20 張背景圖片"},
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
