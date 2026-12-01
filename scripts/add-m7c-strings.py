#!/usr/bin/env python3
"""Add or update the "Did your wallpaper move?" strings in every locale.

    python3 scripts/add-m7c-strings.py && python3 scripts/build-localizations.py

Troubleshooting text and its sources: docs/qa/live-photo-wallpaper-motion.md. "Low Power Mode", "Reduce Motion"
and the Settings path use Apple's own terms per language.
"""
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
LOCALES = ["en", "ar", "da", "de", "es", "fr", "hi", "id", "it", "ja", "ko", "nb", "nl", "pl", "pt-BR", "ru", "sv", "th", "tr", "vi", "zh-Hans", "zh-Hant"]

S = {
"motion.question": {
 "en": "Did your wallpaper move?", "ar": "هل تحرّكت خلفيتك؟", "da": "Bevægede din baggrund sig?", "de": "Hat sich dein Hintergrundbild bewegt?",
 "es": "¿Se movió tu fondo de pantalla?", "fr": "Votre fond d’écran a-t-il bougé ?", "hi": "क्या आपका वॉलपेपर चला?", "id": "Apakah wallpaper Anda bergerak?",
 "it": "Il tuo sfondo si è mosso?", "ja": "壁紙は動きましたか？", "ko": "배경화면이 움직였나요?", "nb": "Beveget bakgrunnen seg?",
 "nl": "Bewoog je achtergrond?", "pl": "Czy tapeta się poruszyła?", "pt-BR": "Seu papel de parede se mexeu?", "ru": "Обои ожили?",
 "sv": "Rörde sig din bakgrund?", "th": "ภาพพื้นหลังของคุณขยับไหม", "tr": "Duvar kağıdın hareket etti mi?", "vi": "Hình nền của bạn có chuyển động không?",
 "zh-Hans": "你的墙纸动起来了吗？", "zh-Hant": "你的背景圖片有動起來嗎？"},
"motion.question.detail": {
 "en": "Lock your iPhone and wake it: the Lock Screen plays the motion once.", "ar": "اقفل iPhone ثم أيقظه: تعرض شاشة القفل الحركة مرة واحدة.",
 "da": "Lås din iPhone, og væk den: Låseskærmen afspiller bevægelsen én gang.", "de": "Sperre dein iPhone und wecke es: Der Sperrbildschirm spielt die Bewegung einmal ab.",
 "es": "Bloquea tu iPhone y actívalo: la pantalla bloqueada reproduce el movimiento una vez.", "fr": "Verrouillez votre iPhone puis réactivez-le : l’écran verrouillé joue le mouvement une fois.",
 "hi": "अपना iPhone लॉक करें और फिर जगाएँ: लॉक स्क्रीन एक बार मोशन चलाती है।", "id": "Kunci iPhone Anda lalu bangunkan: Layar Terkunci memutar gerakannya sekali.",
 "it": "Blocca l’iPhone e riattivalo: la schermata di blocco riproduce il movimento una volta.", "ja": "iPhoneをロックしてからスリープ解除すると、ロック画面で動きが1回再生されます。",
 "ko": "iPhone을 잠갔다가 깨우면 잠금 화면에서 움직임이 한 번 재생됩니다.", "nb": "Lås iPhonen og vekk den: Låseskjermen spiller av bevegelsen én gang.",
 "nl": "Vergrendel je iPhone en activeer hem: het toegangsscherm speelt de beweging één keer af.", "pl": "Zablokuj iPhone’a i go wybudź: ekran blokady odtworzy ruch raz.",
 "pt-BR": "Bloqueie o iPhone e desperte-o: a Tela Bloqueada reproduz o movimento uma vez.", "ru": "Заблокируйте iPhone и выведите из сна: на экране блокировки движение проиграется один раз.",
 "sv": "Lås din iPhone och väck den: låsskärmen spelar upp rörelsen en gång.", "th": "ล็อค iPhone แล้วปลุกขึ้นมา หน้าจอล็อคจะเล่นการเคลื่อนไหวหนึ่งครั้ง",
 "tr": "iPhone’unu kilitle ve uyandır: Kilitli Ekran hareketi bir kez oynatır.", "vi": "Khóa iPhone rồi đánh thức: Màn hình khóa sẽ phát chuyển động một lần.",
 "zh-Hans": "锁定 iPhone 后再唤醒，锁定屏幕会播放一次动态效果。", "zh-Hant": "鎖定 iPhone 後再喚醒，鎖定畫面會播放一次動態效果。"},
"motion.yes": {
 "en": "Yes, it moves", "ar": "نعم، تتحرك", "da": "Ja, den bevæger sig", "de": "Ja, es bewegt sich", "es": "Sí, se mueve", "fr": "Oui, il bouge",
 "hi": "हाँ, चलता है", "id": "Ya, bergerak", "it": "Sì, si muove", "ja": "はい、動きます", "ko": "네, 움직여요", "nb": "Ja, den beveger seg",
 "nl": "Ja, hij beweegt", "pl": "Tak, rusza się", "pt-BR": "Sim, se mexe", "ru": "Да, двигается", "sv": "Ja, den rör sig", "th": "ใช่ ขยับแล้ว",
 "tr": "Evet, hareket ediyor", "vi": "Có, nó chuyển động", "zh-Hans": "动了", "zh-Hant": "有動"},
"motion.no": {
 "en": "No", "ar": "لا", "da": "Nej", "de": "Nein", "es": "No", "fr": "Non", "hi": "नहीं", "id": "Tidak", "it": "No", "ja": "いいえ", "ko": "아니요",
 "nb": "Nei", "nl": "Nee", "pl": "Nie", "pt-BR": "Não", "ru": "Нет", "sv": "Nej", "th": "ไม่", "tr": "Hayır", "vi": "Không", "zh-Hans": "没有", "zh-Hant": "沒有"},
"motion.thanks": {
 "en": "Great. New saves will use the same format.", "ar": "رائع. ستستخدم الحفظات الجديدة التنسيق نفسه.", "da": "Fint. Nye gemte billeder bruger samme format.",
 "de": "Super. Neue Sicherungen nutzen dasselbe Format.", "es": "Genial. Lo próximo que guardes usará el mismo formato.", "fr": "Parfait. Les prochains enregistrements utiliseront le même format.",
 "hi": "बढ़िया। नई सेविंग इसी फ़ॉर्मैट में होगी।", "id": "Bagus. Simpanan berikutnya memakai format yang sama.", "it": "Ottimo. I prossimi salvataggi useranno lo stesso formato.",
 "ja": "よかったです。次からも同じ形式で保存します。", "ko": "좋아요. 앞으로도 같은 형식으로 저장할게요.", "nb": "Flott. Nye lagringer bruker samme format.",
 "nl": "Top. Volgende bewaringen gebruiken hetzelfde formaat.", "pl": "Świetnie. Kolejne zapisy użyją tego samego formatu.", "pt-BR": "Ótimo. Os próximos salvamentos usarão o mesmo formato.",
 "ru": "Отлично. Следующие сохранения будут в том же формате.", "sv": "Toppen. Nya sparningar använder samma format.", "th": "เยี่ยม การบันทึกครั้งต่อไปจะใช้รูปแบบเดียวกัน",
 "tr": "Harika. Yeni kayıtlar aynı biçimi kullanacak.", "vi": "Tuyệt. Các lần lưu sau sẽ dùng cùng định dạng.", "zh-Hans": "太好了。之后保存会沿用这个格式。", "zh-Hant": "太好了。之後儲存會沿用這個格式。"},
"motion.trouble.title": {
 "en": "Let’s get it moving", "ar": "لنجعلها تتحرك", "da": "Lad os få den til at bevæge sig", "de": "So kommt Bewegung hinein", "es": "Hagamos que se mueva",
 "fr": "Faisons-le bouger", "hi": "आइए इसे चलाएँ", "id": "Ayo buat bergerak", "it": "Facciamolo muovere", "ja": "動かすには", "ko": "움직이게 해 볼게요",
 "nb": "La oss få den til å bevege seg", "nl": "Zo krijg je beweging", "pl": "Sprawmy, by się ruszała", "pt-BR": "Vamos fazer ele se mexer", "ru": "Давайте оживим их",
 "sv": "Så får du den att röra sig", "th": "มาทำให้ขยับกัน", "tr": "Hadi hareket ettirelim", "vi": "Cùng làm nó chuyển động", "zh-Hans": "让它动起来", "zh-Hant": "讓它動起來"},
"motion.trouble.body": {
 "en": "Turn off Low Power Mode and Reduce Motion (Settings › Accessibility › Motion), then pick the Live Photo again. In the wallpaper editor, make sure the Live Photo play button is on. Use the saved photo as it is: edited copies, Loop or Bounce effects and copies from shared albums lose motion.",
 "ar": "أوقف وضع الطاقة المنخفضة وتقليل الحركة (الإعدادات › تسهيلات الاستخدام › الحركة)، ثم اختر صورة Live Photo مجددًا. في محرر الخلفية، تأكد من تشغيل زر تشغيل Live Photo. استخدم الصورة المحفوظة كما هي: النسخ المعدّلة وتأثيرات التكرار والارتداد والنسخ من الألبومات المشتركة تفقد الحركة.",
 "da": "Slå Strømsparetilstand og Reducer bevægelse fra (Indstillinger › Tilgængelighed › Bevægelse), og vælg Live Photo-billedet igen. Sørg for, at Live Photo-afspilningsknappen er slået til i baggrundseditoren. Brug det gemte billede, som det er: Redigerede kopier, Loop- eller Bounce-effekter og kopier fra delte album mister bevægelsen.",
 "de": "Deaktiviere den Stromsparmodus und „Bewegung reduzieren“ (Einstellungen › Bedienungshilfen › Bewegung) und wähle das Live Photo erneut. Achte im Hintergrund-Editor darauf, dass die Live Photo-Wiedergabetaste aktiviert ist. Nutze das gesicherte Foto unverändert: Bearbeitete Kopien, Endlos- oder Abprallen-Effekte und Kopien aus geteilten Alben verlieren die Bewegung.",
 "es": "Desactiva el modo de bajo consumo y Reducir movimiento (Ajustes › Accesibilidad › Movimiento) y vuelve a elegir la Live Photo. En el editor de fondos, asegúrate de que el botón de reproducción de Live Photo esté activado. Usa la foto guardada tal cual: las copias editadas, los efectos Bucle o Rebote y las copias de álbumes compartidos pierden el movimiento.",
 "fr": "Désactivez le mode Économie d’énergie et Réduire les animations (Réglages › Accessibilité › Mouvement), puis choisissez à nouveau la Live Photo. Dans l’éditeur de fond d’écran, vérifiez que le bouton de lecture Live Photo est activé. Utilisez la photo enregistrée telle quelle : les copies modifiées, les effets Boucle ou Rebond et les copies d’albums partagés perdent le mouvement.",
 "hi": "लो पावर मोड और कम गति (सेटिंग्ज़ › ऐक्सेसिबिलिटी › गति) बंद करें, फिर Live Photo दोबारा चुनें। वॉलपेपर एडिटर में Live Photo का प्ले बटन चालू रखें। सेव की गई फ़ोटो को वैसे ही इस्तेमाल करें: संपादित कॉपी, लूप या बाउंस इफ़ेक्ट और शेयर किए गए एल्बम की कॉपी में मोशन नहीं रहता।",
 "id": "Matikan Mode Daya Rendah dan Kurangi Gerakan (Pengaturan › Aksesibilitas › Gerakan), lalu pilih Live Photo lagi. Di editor wallpaper, pastikan tombol putar Live Photo menyala. Gunakan foto yang tersimpan apa adanya: salinan yang diedit, efek Loop atau Pantul, dan salinan dari album bersama kehilangan gerakan.",
 "it": "Disattiva Risparmio energetico e Riduci movimento (Impostazioni › Accessibilità › Movimento), poi scegli di nuovo la Live Photo. Nell’editor dello sfondo, assicurati che il pulsante di riproduzione Live Photo sia attivo. Usa la foto salvata così com’è: copie modificate, effetti Loop o Rimbalzo e copie da album condivisi perdono il movimento.",
 "ja": "低電力モードと「視差効果を減らす」（設定 › アクセシビリティ › 動作）をオフにしてから、Live Photosを選び直してください。壁紙エディタでLive Photosの再生ボタンがオンになっていることを確認してください。保存した写真はそのまま使ってください。編集したコピー、ループやバウンスのエフェクト、共有アルバムからのコピーは動きが失われます。",
 "ko": "저전력 모드와 동작 줄이기(설정 › 손쉬운 사용 › 동작)를 끈 다음 Live Photo를 다시 선택하세요. 배경화면 편집기에서 Live Photo 재생 버튼이 켜져 있는지 확인하세요. 저장된 사진을 그대로 사용하세요. 편집한 사본, 루프나 바운스 효과, 공유 앨범의 사본은 움직임이 사라집니다.",
 "nb": "Slå av Strømsparingsmodus og Reduser bevegelse (Innstillinger › Tilgjengelighet › Bevegelse), og velg Live Photo-bildet på nytt. Sørg for at Live Photo-avspillingsknappen er på i bakgrunnsredigereren. Bruk det lagrede bildet slik det er: Redigerte kopier, Loop- eller Sprett-effekter og kopier fra delte album mister bevegelsen.",
 "nl": "Zet de energiebesparingsmodus en 'Verminder beweging' uit (Instellingen › Toegankelijkheid › Beweging) en kies de Live Photo opnieuw. Zorg in de achtergrondeditor dat de Live Photo-afspeelknop aan staat. Gebruik de bewaarde foto zoals hij is: bewerkte kopieën, Herhaal- of Stuiter-effecten en kopieën uit gedeelde albums verliezen de beweging.",
 "pl": "Wyłącz tryb niskiego zużycia energii i Ogranicz ruch (Ustawienia › Dostępność › Ruch), a potem wybierz zdjęcie Live Photo ponownie. W edytorze tapety upewnij się, że przycisk odtwarzania Live Photo jest włączony. Używaj zapisanego zdjęcia bez zmian: edytowane kopie, efekty Pętla lub Odbicie oraz kopie z albumów udostępnionych tracą ruch.",
 "pt-BR": "Desative o Modo de Pouca Energia e Reduzir Movimento (Ajustes › Acessibilidade › Movimento) e escolha a Live Photo de novo. No editor de papel de parede, verifique se o botão de reprodução da Live Photo está ativado. Use a foto salva como está: cópias editadas, efeitos Repetição ou Ricochete e cópias de álbuns compartilhados perdem o movimento.",
 "ru": "Выключите режим энергосбережения и «Уменьшение движения» (Настройки › Универсальный доступ › Движение), затем снова выберите Live Photo. В редакторе обоев проверьте, что кнопка воспроизведения Live Photo включена. Используйте сохранённое фото без изменений: отредактированные копии, эффекты «Петля» или «Маятник» и копии из общих альбомов теряют движение.",
 "sv": "Stäng av Strömsparläge och Minska rörelse (Inställningar › Hjälpmedel › Rörelse) och välj Live Photo-bilden igen. Se till att uppspelningsknappen för Live Photo är på i bakgrundsredigeraren. Använd den sparade bilden som den är: redigerade kopior, Loop- eller Studs-effekter och kopior från delade album tappar rörelsen.",
 "th": "ปิดโหมดประหยัดพลังงานและการลดการเคลื่อนไหว (การตั้งค่า › การช่วยการเข้าถึง › การเคลื่อนไหว) แล้วเลือก Live Photo อีกครั้ง ในตัวแก้ไขภาพพื้นหลัง ตรวจสอบว่าปุ่มเล่น Live Photo เปิดอยู่ ใช้รูปที่บันทึกไว้ตามเดิม สำเนาที่แก้ไข เอฟเฟกต์วนซ้ำหรือเด้งกลับ และสำเนาจากอัลบั้มที่แชร์จะไม่มีการเคลื่อนไหว",
 "tr": "Düşük Güç Modu’nu ve Hareketi Azalt’ı kapat (Ayarlar › Erişilebilirlik › Hareket), sonra Live Photo’yu yeniden seç. Duvar kağıdı düzenleyicisinde Live Photo oynatma düğmesinin açık olduğundan emin ol. Kaydedilen fotoğrafı olduğu gibi kullan: düzenlenmiş kopyalar, Döngü veya Sektirme efektleri ve paylaşılan albümlerden gelen kopyalar hareketi kaybeder.",
 "vi": "Tắt Chế độ nguồn điện thấp và Giảm chuyển động (Cài đặt › Trợ năng › Chuyển động), rồi chọn lại Live Photo. Trong trình chỉnh sửa hình nền, hãy bật nút phát Live Photo. Dùng ảnh đã lưu như nguyên bản: bản sao đã sửa, hiệu ứng Lặp lại hoặc Nảy và bản sao từ album được chia sẻ sẽ mất chuyển động.",
 "zh-Hans": "请关闭低电量模式和“减弱动态效果”（设置 › 辅助功能 › 动态效果），然后重新选择这张实况照片。在墙纸编辑器中，确认实况照片的播放按钮已打开。请直接使用保存的照片：编辑过的副本、循环播放或来回播放效果以及共享相簿中的副本都会失去动态效果。",
 "zh-Hant": "請關閉低耗電模式和「減少動態效果」（設定 › 輔助使用 › 動態效果），然後重新選擇這張原況照片。在背景圖片編輯器中，確認原況照片的播放按鈕已開啟。請直接使用儲存的照片：編輯過的副本、重複播放或來回彈跳效果，以及共享相簿中的副本都會失去動態效果。"},
"motion.resave": {
 "en": "Save a compatibility version", "ar": "احفظ نسخة متوافقة", "da": "Gem en kompatibel version", "de": "Kompatible Version sichern", "es": "Guardar una versión compatible",
 "fr": "Enregistrer une version compatible", "hi": "संगत संस्करण सेव करें", "id": "Simpan versi kompatibel", "it": "Salva una versione compatibile", "ja": "互換バージョンを保存",
 "ko": "호환 버전 저장", "nb": "Lagre en kompatibel versjon", "nl": "Bewaar een compatibele versie", "pl": "Zapisz wersję zgodną", "pt-BR": "Salvar uma versão compatível",
 "ru": "Сохранить совместимую версию", "sv": "Spara en kompatibel version", "th": "บันทึกเวอร์ชันที่เข้ากันได้", "tr": "Uyumlu sürümü kaydet", "vi": "Lưu phiên bản tương thích",
 "zh-Hans": "保存兼容版本", "zh-Hant": "儲存相容版本"},
"motion.saving": {
 "en": "Saving a compatibility version…", "ar": "جارٍ حفظ نسخة متوافقة…", "da": "Gemmer en kompatibel version …", "de": "Kompatible Version wird gesichert …",
 "es": "Guardando una versión compatible…", "fr": "Enregistrement d’une version compatible…", "hi": "संगत संस्करण सेव हो रहा है…", "id": "Menyimpan versi kompatibel…",
 "it": "Salvataggio della versione compatibile…", "ja": "互換バージョンを保存中…", "ko": "호환 버전 저장 중…", "nb": "Lagrer en kompatibel versjon …",
 "nl": "Compatibele versie bewaren…", "pl": "Zapisywanie wersji zgodnej…", "pt-BR": "Salvando uma versão compatível…", "ru": "Сохраняем совместимую версию…",
 "sv": "Sparar en kompatibel version …", "th": "กำลังบันทึกเวอร์ชันที่เข้ากันได้…", "tr": "Uyumlu sürüm kaydediliyor…", "vi": "Đang lưu phiên bản tương thích…",
 "zh-Hans": "正在保存兼容版本…", "zh-Hant": "正在儲存相容版本…"},
"motion.resaved": {
 "en": "Saved to Photos. Set it as your wallpaper again, then come back here.", "ar": "تم الحفظ في الصور. عيّنها خلفية مرة أخرى، ثم عُد إلى هنا.",
 "da": "Gemt i Fotos. Brug det som baggrund igen, og kom så tilbage hertil.", "de": "In Fotos gesichert. Lege es erneut als Hintergrundbild fest und komm dann hierher zurück.",
 "es": "Guardado en Fotos. Configúralo de nuevo como fondo y vuelve aquí.", "fr": "Enregistré dans Photos. Définissez-le à nouveau comme fond d’écran, puis revenez ici.",
 "hi": "फ़ोटो में सेव हो गया। इसे फिर से वॉलपेपर बनाएँ, फिर यहाँ लौटें।", "id": "Tersimpan di Foto. Jadikan wallpaper lagi, lalu kembali ke sini.",
 "it": "Salvato in Foto. Impostalo di nuovo come sfondo, poi torna qui.", "ja": "写真に保存しました。もう一度壁紙に設定してから、ここに戻ってください。",
 "ko": "사진에 저장했어요. 다시 배경화면으로 설정한 다음 여기로 돌아오세요.", "nb": "Lagret i Bilder. Bruk det som bakgrunn igjen, og kom så tilbake hit.",
 "nl": "Bewaard in Foto’s. Stel hem opnieuw in als achtergrond en kom dan hier terug.", "pl": "Zapisano w Zdjęciach. Ustaw je ponownie jako tapetę i wróć tutaj.",
 "pt-BR": "Salvo no Fotos. Defina como papel de parede de novo e volte aqui.", "ru": "Сохранено в «Фото». Снова установите его как обои и вернитесь сюда.",
 "sv": "Sparad i Bilder. Ställ in den som bakgrund igen och kom sedan tillbaka hit.", "th": "บันทึกในรูปภาพแล้ว ตั้งเป็นภาพพื้นหลังอีกครั้ง แล้วกลับมาที่นี่",
 "tr": "Fotoğraflar’a kaydedildi. Yeniden duvar kağıdı yap, sonra buraya dön.", "vi": "Đã lưu vào Ảnh. Hãy đặt lại làm hình nền rồi quay lại đây.",
 "zh-Hans": "已存入“照片”。请再次设为墙纸，然后回到这里。", "zh-Hant": "已存入「照片」。請再次設為背景圖片，然後回到這裡。"},
"motion.closing.title": {
 "en": "This one stays still on your iPhone", "ar": "ستبقى هذه ثابتة على iPhone", "da": "Denne forbliver stille på din iPhone", "de": "Dieses bleibt auf deinem iPhone unbewegt",
 "es": "Este se queda quieto en tu iPhone", "fr": "Celui-ci reste fixe sur votre iPhone", "hi": "यह आपके iPhone पर स्थिर रहेगा", "id": "Yang ini tetap diam di iPhone Anda",
 "it": "Questo resta fermo sul tuo iPhone", "ja": "この壁紙はお使いのiPhoneでは静止画になります", "ko": "이 배경화면은 iPhone에서 정지 화면으로 보여요", "nb": "Denne forblir stille på iPhonen din",
 "nl": "Deze blijft stil op je iPhone", "pl": "Ta pozostanie nieruchoma na Twoim iPhonie", "pt-BR": "Este fica parado no seu iPhone", "ru": "На вашем iPhone эти обои останутся статичными",
 "sv": "Den här står still på din iPhone", "th": "ภาพนี้จะนิ่งบน iPhone ของคุณ", "tr": "Bu, iPhone’unda sabit kalacak", "vi": "Hình này sẽ đứng yên trên iPhone của bạn",
 "zh-Hans": "这张墙纸在你的 iPhone 上会保持静止", "zh-Hant": "這張背景圖片在你的 iPhone 上會保持靜止"},
"motion.closing.body": {
 "en": "We tried every format we have. iOS decides which Live Photos move and does not say why, so this one stays a still wallpaper. Other scenes or your own videos may still move.",
 "ar": "جرّبنا كل التنسيقات المتاحة لدينا. يقرر iOS أي صور Live Photo تتحرك دون أن يوضح السبب، لذا ستبقى هذه خلفية ثابتة. قد تتحرك مشاهد أخرى أو مقاطع الفيديو الخاصة بك.",
 "da": "Vi har prøvet alle vores formater. iOS bestemmer, hvilke Live Photo-billeder der bevæger sig, og siger ikke hvorfor, så denne forbliver en stillestående baggrund. Andre scener eller dine egne videoer kan stadig bevæge sig.",
 "de": "Wir haben jedes Format ausprobiert. iOS entscheidet ohne Begründung, welche Live Photos sich bewegen, daher bleibt dieses ein Standbild. Andere Szenen oder deine eigenen Videos bewegen sich vielleicht trotzdem.",
 "es": "Probamos todos los formatos que tenemos. iOS decide qué Live Photos se mueven y no explica por qué, así que este se queda como fondo fijo. Otras escenas o tus propios videos pueden moverse.",
 "fr": "Nous avons essayé tous nos formats. iOS décide quelles Live Photos bougent sans dire pourquoi : celui-ci reste donc un fond d’écran fixe. D’autres scènes ou vos propres vidéos peuvent encore bouger.",
 "hi": "हमने अपने सभी फ़ॉर्मैट आज़माए। कौन-सी Live Photo चलेगी, यह iOS तय करता है और कारण नहीं बताता, इसलिए यह स्थिर वॉलपेपर रहेगा। दूसरे दृश्य या आपके अपने वीडियो चल सकते हैं।",
 "id": "Kami sudah mencoba semua format yang ada. iOS menentukan Live Photo mana yang bergerak tanpa menjelaskan alasannya, jadi yang ini tetap menjadi wallpaper diam. Adegan lain atau video Anda sendiri mungkin tetap bergerak.",
 "it": "Abbiamo provato tutti i formati disponibili. iOS decide quali Live Photo si muovono senza spiegare perché, quindi questo resta uno sfondo fisso. Altre scene o i tuoi video potrebbero muoversi.",
 "ja": "用意しているすべての形式を試しました。どのLive Photosが動くかはiOSが理由を示さずに決めるため、この壁紙は静止画のままになります。ほかのシーンやご自身の動画なら動く場合があります。",
 "ko": "가지고 있는 모든 형식을 시도했어요. 어떤 Live Photo가 움직일지는 iOS가 이유 없이 정하기 때문에 이 배경화면은 정지 화면으로 남아요. 다른 장면이나 직접 찍은 동영상은 움직일 수 있어요.",
 "nb": "Vi har prøvd alle formatene våre. iOS bestemmer hvilke Live Photo-bilder som beveger seg, uten å si hvorfor, så denne forblir en stillestående bakgrunn. Andre scener eller dine egne videoer kan fortsatt bevege seg.",
 "nl": "We hebben al onze formaten geprobeerd. iOS bepaalt welke Live Photos bewegen en zegt niet waarom, dus deze blijft een stilstaande achtergrond. Andere scènes of je eigen video’s kunnen wel bewegen.",
 "pl": "Wypróbowaliśmy wszystkie nasze formaty. iOS decyduje, które zdjęcia Live Photo się ruszają, i nie podaje powodu, więc ta tapeta pozostanie nieruchoma. Inne sceny lub Twoje własne filmy mogą się ruszać.",
 "pt-BR": "Testamos todos os formatos que temos. O iOS decide quais Live Photos se mexem e não diz por quê, então este fica como papel de parede parado. Outras cenas ou seus próprios vídeos ainda podem se mexer.",
 "ru": "Мы попробовали все наши форматы. iOS сама решает, какие Live Photo двигаются, и не объясняет почему, поэтому эти обои останутся статичными. Другие сцены или ваши собственные видео могут двигаться.",
 "sv": "Vi har provat alla våra format. iOS avgör vilka Live Photo-bilder som rör sig och säger inte varför, så den här blir en stillbild. Andra scener eller dina egna videor kan fortfarande röra sig.",
 "th": "เราลองทุกรูปแบบที่มีแล้ว iOS เป็นผู้ตัดสินว่า Live Photo ใดจะขยับโดยไม่บอกเหตุผล ภาพนี้จึงเป็นภาพพื้นหลังแบบนิ่ง ฉากอื่นหรือวิดีโอของคุณเองอาจยังขยับได้",
 "tr": "Elimizdeki tüm biçimleri denedik. Hangi Live Photo’ların hareket edeceğine iOS karar veriyor ve nedenini söylemiyor; bu yüzden bu duvar kağıdı sabit kalacak. Diğer sahneler veya kendi videoların yine de hareket edebilir.",
 "vi": "Chúng tôi đã thử mọi định dạng hiện có. iOS tự quyết định Live Photo nào được chuyển động và không cho biết lý do, nên hình này sẽ là hình nền tĩnh. Các cảnh khác hoặc video của riêng bạn vẫn có thể chuyển động.",
 "zh-Hans": "我们已经试过所有格式。哪些实况照片能动由 iOS 决定，且不会说明原因，所以这张会保持为静态墙纸。其他场景或你自己的视频仍可能动起来。",
 "zh-Hant": "我們已經試過所有格式。哪些原況照片能動由 iOS 決定，且不會說明原因，所以這張會保持為靜態背景圖片。其他場景或你自己的影片仍可能動起來。"},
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
