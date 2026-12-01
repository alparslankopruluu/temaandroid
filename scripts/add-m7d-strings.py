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
"motion.notNow": {
 "en": "Not now", "ar": "ليس الآن", "da": "Ikke nu", "de": "Nicht jetzt", "es": "Ahora no", "fr": "Pas maintenant",
 "hi": "अभी नहीं", "id": "Nanti saja", "it": "Non ora", "ja": "今はしない", "ko": "나중에", "nb": "Ikke nå", "nl": "Niet nu",
 "pl": "Nie teraz", "pt-BR": "Agora não", "ru": "Не сейчас", "sv": "Inte nu", "th": "ไว้ทีหลัง", "tr": "Şimdi değil",
 "vi": "Để sau", "zh-Hans": "以后再说", "zh-Hant": "以後再說"},
"motion.clipMissing": {
 "en": "That video is no longer on this iPhone. Pick the video again to save another version.",
 "ar": "لم يعد هذا الفيديو موجودًا على iPhone. اختر الفيديو مرة أخرى لحفظ نسخة أخرى.",
 "da": "Den video findes ikke længere på denne iPhone. Vælg videoen igen for at gemme en anden version.",
 "de": "Dieses Video ist nicht mehr auf diesem iPhone. Wähle das Video erneut, um eine andere Version zu sichern.",
 "es": "Ese vídeo ya no está en este iPhone. Vuelve a elegir el vídeo para guardar otra versión.",
 "fr": "Cette vidéo n’est plus sur cet iPhone. Choisis à nouveau la vidéo pour enregistrer une autre version.",
 "hi": "वह वीडियो अब इस iPhone पर नहीं है। दूसरा वर्शन सहेजने के लिए वीडियो फिर से चुनें।",
 "id": "Video itu sudah tidak ada di iPhone ini. Pilih videonya lagi untuk menyimpan versi lain.",
 "it": "Quel video non è più su questo iPhone. Scegli di nuovo il video per salvare un’altra versione.",
 "ja": "そのビデオはこのiPhoneにもうありません。別のバージョンを保存するには、ビデオをもう一度選んでください。",
 "ko": "그 비디오가 이 iPhone에 더 이상 없습니다. 다른 버전을 저장하려면 비디오를 다시 선택하세요.",
 "nb": "Den videoen finnes ikke lenger på denne iPhonen. Velg videoen på nytt for å lagre en annen versjon.",
 "nl": "Die video staat niet meer op deze iPhone. Kies de video opnieuw om een andere versie te bewaren.",
 "pl": "Tego wideo nie ma już na tym iPhonie. Wybierz wideo ponownie, aby zapisać inną wersję.",
 "pt-BR": "Esse vídeo não está mais neste iPhone. Escolha o vídeo de novo para salvar outra versão.",
 "ru": "Этого видео больше нет на iPhone. Выберите видео снова, чтобы сохранить другую версию.",
 "sv": "Den videon finns inte längre på den här iPhonen. Välj videon igen för att spara en annan version.",
 "th": "วิดีโอนั้นไม่อยู่ใน iPhone เครื่องนี้แล้ว เลือกวิดีโออีกครั้งเพื่อบันทึกอีกเวอร์ชัน",
 "tr": "Bu video artık bu iPhone’da yok. Başka bir sürüm kaydetmek için videoyu yeniden seç.",
 "vi": "Video đó không còn trên iPhone này. Hãy chọn lại video để lưu một phiên bản khác.",
 "zh-Hans": "这个视频已不在此 iPhone 上。请重新选择视频以存储另一个版本。",
 "zh-Hant": "這部影片已不在此 iPhone 上。請重新選擇影片以儲存另一個版本。"},
"ai.error.proMismatch.title": {
 "en": "We couldn’t confirm your Pro", "ar": "تعذّر تأكيد اشتراك Pro", "da": "Vi kunne ikke bekræfte dit Pro",
 "de": "Wir konnten dein Pro nicht bestätigen", "es": "No pudimos confirmar tu Pro", "fr": "Impossible de confirmer ton Pro",
 "hi": "हम आपके Pro की पुष्टि नहीं कर सके", "id": "Kami tidak dapat memastikan Pro Anda", "it": "Non siamo riusciti a confermare il tuo Pro",
 "ja": "Proを確認できませんでした", "ko": "Pro를 확인하지 못했습니다", "nb": "Vi kunne ikke bekrefte Pro-abonnementet ditt",
 "nl": "We konden je Pro niet bevestigen", "pl": "Nie udało się potwierdzić Twojego Pro", "pt-BR": "Não conseguimos confirmar seu Pro",
 "ru": "Не удалось подтвердить Pro", "sv": "Vi kunde inte bekräfta ditt Pro", "th": "ยืนยันสถานะ Pro ของคุณไม่ได้",
 "tr": "Pro aboneliğini doğrulayamadık", "vi": "Chúng tôi chưa xác nhận được gói Pro của bạn", "zh-Hans": "无法确认你的 Pro",
 "zh-Hant": "無法確認你的 Pro"},
"ai.error.proMismatch.detail": {
 "en": "Restore your purchases, then try again. This try didn’t count.",
 "ar": "استعد مشترياتك ثم حاول مرة أخرى. لم تُحتسب هذه المحاولة.",
 "da": "Gendan dine køb, og prøv igen. Dette forsøg talte ikke med.",
 "de": "Stelle deine Käufe wieder her und versuche es erneut. Dieser Versuch zählt nicht.",
 "es": "Restaura tus compras e inténtalo de nuevo. Este intento no ha contado.",
 "fr": "Restaure tes achats, puis réessaie. Cet essai n’a pas été compté.",
 "hi": "अपनी खरीदारी बहाल करें, फिर दोबारा कोशिश करें। यह कोशिश गिनी नहीं गई।",
 "id": "Pulihkan pembelian Anda, lalu coba lagi. Percobaan ini tidak dihitung.",
 "it": "Ripristina gli acquisti e riprova. Questo tentativo non è stato conteggiato.",
 "ja": "購入を復元してから、もう一度お試しください。今回の試行はカウントされていません。",
 "ko": "구입 항목을 복원한 다음 다시 시도하세요. 이번 시도는 차감되지 않았습니다.",
 "nb": "Gjenopprett kjøpene dine, og prøv igjen. Dette forsøket ble ikke telt.",
 "nl": "Herstel je aankopen en probeer het opnieuw. Deze poging telde niet mee.",
 "pl": "Przywróć zakupy i spróbuj ponownie. Ta próba nie została policzona.",
 "pt-BR": "Restaure suas compras e tente de novo. Esta tentativa não contou.",
 "ru": "Восстановите покупки и попробуйте снова. Эта попытка не засчитана.",
 "sv": "Återställ dina köp och försök igen. Det här försöket räknades inte.",
 "th": "กู้คืนการซื้อ แล้วลองอีกครั้ง ครั้งนี้ไม่ถูกนับ",
 "tr": "Satın alımlarını geri yükle ve tekrar dene. Bu deneme sayılmadı.",
 "vi": "Hãy khôi phục giao dịch mua rồi thử lại. Lần thử này không bị tính.",
 "zh-Hans": "请恢复购买项目后重试。这次尝试不计入次数。",
 "zh-Hant": "請回復購買項目後再試一次。這次嘗試不計入次數。"},
"package.installOneTap": {
 "en": "Install in one tap", "ar": "التثبيت بنقرة واحدة", "da": "Installer med ét tryk", "de": "Mit einem Tippen installieren",
 "es": "Instalar con un toque", "fr": "Installer en un geste", "hi": "एक टैप में इंस्टॉल करें", "id": "Pasang dengan sekali ketuk",
 "it": "Installa con un tocco", "ja": "ワンタップでインストール", "ko": "한 번에 설치", "nb": "Installer med ett trykk",
 "nl": "Installeer met één tik", "pl": "Zainstaluj jednym stuknięciem", "pt-BR": "Instalar com um toque", "ru": "Установить в одно касание",
 "sv": "Installera med ett tryck", "th": "ติดตั้งในแตะเดียว", "tr": "Tek dokunuşla yükle", "vi": "Cài đặt chỉ với một chạm",
 "zh-Hans": "一键安装", "zh-Hant": "一鍵安裝"},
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
