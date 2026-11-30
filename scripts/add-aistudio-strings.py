#!/usr/bin/env python3
"""Add or update the AI Studio strings in every locale.

    python3 scripts/add-aistudio-strings.py && python3 scripts/build-localizations.py

Each row lists the 22 locales in LOCALES order.
"""
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
LOCALES = ["en", "ar", "da", "de", "es", "fr", "hi", "id", "it", "ja", "ko", "nb", "nl", "pl", "pt-BR", "ru", "sv", "th", "tr", "vi", "zh-Hans", "zh-Hant"]

ROWS = {
"ai.title": ["AI Studio", "استوديو الذكاء الاصطناعي", "AI-studie", "KI-Studio", "Estudio IA", "Studio IA", "AI स्टूडियो", "Studio AI", "Studio IA", "AIスタジオ", "AI 스튜디오", "AI-studio", "AI-studio", "Studio AI", "Estúdio IA", "ИИ-студия", "AI-studio", "สตูดิโอ AI", "AI Stüdyo", "Studio AI", "AI 工作室", "AI 工作室"],
"ai.subtitle": [
 "Pick a subject, a style and a mood. We paint a wallpaper just for you.",
 "اختر موضوعًا وأسلوبًا وحالة مزاجية، وسنرسم لك خلفية خاصة بك.",
 "Vælg et motiv, en stil og en stemning. Vi maler en baggrund kun til dig.",
 "Wähle Motiv, Stil und Stimmung. Wir malen ein Hintergrundbild nur für dich.",
 "Elige un tema, un estilo y un ambiente. Pintamos un fondo solo para ti.",
 "Choisis un sujet, un style et une ambiance. On peint un fond d’écran rien que pour toi.",
 "एक विषय, एक स्टाइल और एक मूड चुनें। हम सिर्फ़ आपके लिए वॉलपेपर बनाएंगे।",
 "Pilih subjek, gaya, dan suasana. Kami melukis wallpaper khusus untuk Anda.",
 "Scegli soggetto, stile e atmosfera. Dipingiamo uno sfondo solo per te.",
 "被写体・スタイル・ムードを選ぶだけ。あなただけの壁紙を描きます。",
 "주제, 스타일, 분위기를 고르세요. 나만의 배경화면을 그려 드립니다.",
 "Velg motiv, stil og stemning. Vi maler en bakgrunn bare til deg.",
 "Kies een onderwerp, stijl en sfeer. Wij schilderen een achtergrond speciaal voor jou.",
 "Wybierz motyw, styl i nastrój. Namalujemy tapetę specjalnie dla Ciebie.",
 "Escolha um tema, um estilo e um clima. Pintamos um fundo só para você.",
 "Выберите сюжет, стиль и настроение — мы нарисуем обои специально для вас.",
 "Välj motiv, stil och stämning. Vi målar en bakgrund bara för dig.",
 "เลือกหัวข้อ สไตล์ และอารมณ์ เราจะวาดภาพพื้นหลังเฉพาะคุณ",
 "Bir konu, bir stil ve bir hava seç. Sana özel bir duvar kâğıdı çizelim.",
 "Chọn chủ đề, phong cách và cảm xúc. Chúng tôi vẽ hình nền dành riêng cho bạn.",
 "选择主题、风格和氛围，为你绘制专属壁纸。",
 "選擇主題、風格和氛圍，為你繪製專屬背景圖片。"],
"ai.section.subject": ["Subject", "الموضوع", "Motiv", "Motiv", "Tema", "Sujet", "विषय", "Subjek", "Soggetto", "被写体", "주제", "Motiv", "Onderwerp", "Motyw", "Tema", "Сюжет", "Motiv", "หัวข้อ", "Konu", "Chủ đề", "主题", "主題"],
"ai.section.style": ["Style", "الأسلوب", "Stil", "Stil", "Estilo", "Style", "स्टाइल", "Gaya", "Stile", "スタイル", "스타일", "Stil", "Stijl", "Styl", "Estilo", "Стиль", "Stil", "สไตล์", "Stil", "Phong cách", "风格", "風格"],
"ai.section.mood": ["Mood", "المزاج", "Stemning", "Stimmung", "Ambiente", "Ambiance", "मूड", "Suasana", "Atmosfera", "ムード", "분위기", "Stemning", "Sfeer", "Nastrój", "Clima", "Настроение", "Stämning", "อารมณ์", "Hava", "Cảm xúc", "氛围", "氛圍"],
"ai.depth.title": ["Depth composition", "تكوين بعمق", "Dybdekomposition", "Tiefenkomposition", "Composición con profundidad", "Composition en profondeur", "डेप्थ कंपोज़िशन", "Komposisi kedalaman", "Composizione in profondità", "奥行き構図", "심도 구도", "Dybdekomposisjon", "Dieptecompositie", "Kompozycja z głębią", "Composição com profundidade", "Композиция с глубиной", "Djupkomposition", "องค์ประกอบมิติลึก", "Derinlik kompozisyonu", "Bố cục chiều sâu", "景深构图", "景深構圖"],
"ai.depth.detail": [
 "Frames the subject so the Lock Screen depth effect can place it in front of the clock.",
 "يضع الموضوع بحيث يتمكن تأثير العمق في شاشة القفل من إظهاره أمام الساعة.",
 "Placerer motivet, så låseskærmens dybdeeffekt kan vise det foran uret.",
 "Platziert das Motiv so, dass der Tiefeneffekt es vor die Uhr stellen kann.",
 "Encuadra el tema para que el efecto de profundidad lo ponga delante del reloj.",
 "Cadre le sujet pour que l’effet de profondeur le place devant l’horloge.",
 "विषय को ऐसे रखता है कि लॉक स्क्रीन का डेप्थ इफ़ेक्ट उसे घड़ी के आगे दिखा सके।",
 "Membingkai subjek agar efek kedalaman Layar Kunci bisa menaruhnya di depan jam.",
 "Inquadra il soggetto perché l’effetto profondità lo porti davanti all’orologio.",
 "ロック画面の深度エフェクトで被写体が時計の前に出るように構図を整えます。",
 "잠금 화면 심도 효과로 주제가 시계 앞에 오도록 구도를 잡습니다.",
 "Plasserer motivet slik at dybdeeffekten kan vise det foran klokken.",
 "Kadreert het onderwerp zodat het diepte-effect het voor de klok kan zetten.",
 "Kadruje motyw tak, by efekt głębi umieścił go przed zegarem.",
 "Enquadra o tema para que o efeito de profundidade o coloque à frente do relógio.",
 "Кадрирует сюжет так, чтобы эффект глубины поставил его перед часами.",
 "Placerar motivet så att djupeffekten kan visa det framför klockan.",
 "จัดวางหัวข้อให้เอฟเฟกต์มิติลึกของหน้าจอล็อกวางไว้หน้านาฬิกาได้",
 "Konuyu, kilit ekranı derinlik efekti onu saatin önüne alabilecek şekilde yerleştirir.",
 "Bố cục chủ thể để hiệu ứng chiều sâu đặt nó trước đồng hồ.",
 "调整构图，让锁定屏幕的景深效果把主体放到时钟前面。",
 "調整構圖，讓鎖定畫面的景深效果把主體放到時鐘前面。"],
"ai.notice": [
 "Made by AI from your picks only. Nothing you type is sent.",
 "تُنشأ بالذكاء الاصطناعي من اختياراتك فقط. لا يُرسل أي نص تكتبه.",
 "Lavet af AI kun ud fra dine valg. Intet, du skriver, sendes.",
 "Von KI nur aus deiner Auswahl erstellt. Es wird kein Text von dir gesendet.",
 "Creado por IA solo con tus elecciones. No se envía nada que escribas.",
 "Créé par IA à partir de tes choix uniquement. Aucun texte saisi n’est envoyé.",
 "सिर्फ़ आपके चुनावों से AI द्वारा बनाया गया। आपका लिखा कुछ नहीं भेजा जाता।",
 "Dibuat AI hanya dari pilihan Anda. Tidak ada teks Anda yang dikirim.",
 "Creato dall’IA solo dalle tue scelte. Non viene inviato nulla che scrivi.",
 "選んだ項目だけをもとにAIが作成します。入力した文章は送信されません。",
 "선택한 항목만으로 AI가 만듭니다. 입력한 텍스트는 전송되지 않습니다.",
 "Laget av AI kun fra valgene dine. Ingenting du skriver, sendes.",
 "Door AI gemaakt op basis van alleen je keuzes. Er wordt geen tekst verstuurd.",
 "Tworzone przez AI wyłącznie z Twoich wyborów. Nic, co wpiszesz, nie jest wysyłane.",
 "Criado por IA só com suas escolhas. Nada que você digita é enviado.",
 "Создаётся ИИ только по вашему выбору. Никакой текст не отправляется.",
 "Skapas av AI enbart utifrån dina val. Inget du skriver skickas.",
 "AI สร้างจากตัวเลือกของคุณเท่านั้น ไม่มีการส่งข้อความที่คุณพิมพ์",
 "Yalnızca seçimlerinden yapay zekâ ile oluşturulur. Yazdığın hiçbir şey gönderilmez.",
 "AI tạo chỉ từ lựa chọn của bạn. Không gửi nội dung bạn nhập.",
 "仅根据你的选择由 AI 生成，不会发送任何输入文字。",
 "僅根據你的選擇由 AI 產生，不會傳送任何輸入文字。"],
"ai.generate": ["Generate wallpaper", "إنشاء خلفية", "Lav baggrund", "Hintergrund erstellen", "Crear fondo", "Créer le fond d’écran", "वॉलपेपर बनाएं", "Buat wallpaper", "Crea sfondo", "壁紙を作成", "배경화면 만들기", "Lag bakgrunn", "Maak achtergrond", "Utwórz tapetę", "Criar fundo", "Создать обои", "Skapa bakgrund", "สร้างภาพพื้นหลัง", "Duvar kâğıdı oluştur", "Tạo hình nền", "生成壁纸", "產生背景圖片"],
"ai.generating": ["Painting your wallpaper…", "جارٍ رسم خلفيتك…", "Maler din baggrund…", "Dein Hintergrund wird gemalt …", "Pintando tu fondo…", "Ton fond d’écran se peint…", "आपका वॉलपेपर बन रहा है…", "Melukis wallpaper Anda…", "Sto dipingendo il tuo sfondo…", "壁紙を描いています…", "배경화면을 그리는 중…", "Maler bakgrunnen din …", "Je achtergrond wordt geschilderd…", "Malujemy Twoją tapetę…", "Pintando seu fundo…", "Рисуем ваши обои…", "Målar din bakgrund …", "กำลังวาดภาพพื้นหลัง…", "Duvar kâğıdın çiziliyor…", "Đang vẽ hình nền…", "正在绘制壁纸…", "正在繪製背景圖片…"],
"ai.generating.detail": ["This usually takes 10 to 30 seconds.", "يستغرق ذلك عادةً من 10 إلى 30 ثانية.", "Det tager normalt 10 til 30 sekunder.", "Das dauert meist 10 bis 30 Sekunden.", "Suele tardar entre 10 y 30 segundos.", "Cela prend en général 10 à 30 secondes.", "आमतौर पर 10 से 30 सेकंड लगते हैं।", "Biasanya butuh 10 hingga 30 detik.", "Di solito servono da 10 a 30 secondi.", "通常10〜30秒ほどかかります。", "보통 10~30초 정도 걸립니다.", "Det tar vanligvis 10 til 30 sekunder.", "Dit duurt meestal 10 tot 30 seconden.", "Zwykle trwa to od 10 do 30 sekund.", "Isso costuma levar de 10 a 30 segundos.", "Обычно это занимает 10–30 секунд.", "Det tar oftast 10 till 30 sekunder.", "โดยปกติใช้เวลา 10 ถึง 30 วินาที", "Bu genellikle 10 ila 30 saniye sürer.", "Thường mất khoảng 10 đến 30 giây.", "通常需要 10 到 30 秒。", "通常需要 10 到 30 秒。"],
"ai.allowance.free": ["%1$lld of %2$lld free wallpapers left", "تبقّى %1$lld من %2$lld خلفيات مجانية", "%1$lld af %2$lld gratis baggrunde tilbage", "Noch %1$lld von %2$lld kostenlosen Hintergründen", "Te quedan %1$lld de %2$lld fondos gratis", "Encore %1$lld fonds gratuits sur %2$lld", "%2$lld में से %1$lld मुफ़्त वॉलपेपर बचे हैं", "Sisa %1$lld dari %2$lld wallpaper gratis", "Ti restano %1$lld sfondi gratis su %2$lld", "無料の壁紙 残り%1$lld/%2$lld", "무료 배경화면 %2$lld개 중 %1$lld개 남음", "%1$lld av %2$lld gratis bakgrunner igjen", "Nog %1$lld van %2$lld gratis achtergronden", "Pozostało %1$lld z %2$lld darmowych tapet", "Restam %1$lld de %2$lld fundos grátis", "Осталось бесплатных обоев: %1$lld из %2$lld", "%1$lld av %2$lld gratis bakgrunder kvar", "เหลือภาพฟรี %1$lld จาก %2$lld", "%2$lld ücretsiz duvar kâğıdından %1$lld kaldı", "Còn %1$lld/%2$lld hình nền miễn phí", "免费壁纸剩余 %1$lld/%2$lld", "免費背景圖片剩餘 %1$lld/%2$lld"],
"ai.allowance.pro": ["%1$lld of %2$lld left this month", "تبقّى %1$lld من %2$lld هذا الشهر", "%1$lld af %2$lld tilbage denne måned", "Noch %1$lld von %2$lld in diesem Monat", "Te quedan %1$lld de %2$lld este mes", "Encore %1$lld sur %2$lld ce mois-ci", "इस महीने %2$lld में से %1$lld बचे हैं", "Sisa %1$lld dari %2$lld bulan ini", "Ne restano %1$lld su %2$lld questo mese", "今月の残り %1$lld/%2$lld", "이번 달 %2$lld개 중 %1$lld개 남음", "%1$lld av %2$lld igjen denne måneden", "Nog %1$lld van %2$lld deze maand", "Pozostało %1$lld z %2$lld w tym miesiącu", "Restam %1$lld de %2$lld este mês", "Осталось в этом месяце: %1$lld из %2$lld", "%1$lld av %2$lld kvar den här månaden", "เดือนนี้เหลือ %1$lld จาก %2$lld", "Bu ay %2$lld hakkından %1$lld kaldı", "Còn %1$lld/%2$lld trong tháng này", "本月剩余 %1$lld/%2$lld", "本月剩餘 %1$lld/%2$lld"],
"ai.save": ["Save to Photos", "حفظ في الصور", "Gem i Fotos", "In Fotos sichern", "Guardar en Fotos", "Enregistrer dans Photos", "Photos में सहेजें", "Simpan ke Foto", "Salva in Foto", "「写真」に保存", "사진에 저장", "Lagre i Bilder", "Bewaar in Foto’s", "Zapisz w Zdjęciach", "Salvar em Fotos", "Сохранить в «Фото»", "Spara i Bilder", "บันทึกลงในรูปภาพ", "Fotoğraflar’a kaydet", "Lưu vào Ảnh", "存储到“照片”", "儲存到「照片」"],
"ai.saved": ["Saved to Photos", "تم الحفظ في الصور", "Gemt i Fotos", "In Fotos gesichert", "Guardado en Fotos", "Enregistré dans Photos", "Photos में सहेजा गया", "Tersimpan di Foto", "Salvato in Foto", "「写真」に保存しました", "사진에 저장됨", "Lagret i Bilder", "Bewaard in Foto’s", "Zapisano w Zdjęciach", "Salvo em Fotos", "Сохранено в «Фото»", "Sparad i Bilder", "บันทึกลงในรูปภาพแล้ว", "Fotoğraflar’a kaydedildi", "Đã lưu vào Ảnh", "已存储到“照片”", "已儲存到「照片」"],
"ai.regenerate": ["Regenerate", "إعادة الإنشاء", "Lav igen", "Neu erstellen", "Volver a crear", "Recréer", "फिर से बनाएं", "Buat ulang", "Rigenera", "もう一度作成", "다시 만들기", "Lag på nytt", "Opnieuw maken", "Utwórz ponownie", "Criar de novo", "Создать заново", "Skapa igen", "สร้างใหม่", "Yeniden oluştur", "Tạo lại", "重新生成", "重新產生"],
"ai.change": ["Change picks", "تغيير الاختيارات", "Skift valg", "Auswahl ändern", "Cambiar elección", "Modifier les choix", "चुनाव बदलें", "Ubah pilihan", "Cambia scelte", "選び直す", "선택 변경", "Endre valg", "Keuze wijzigen", "Zmień wybór", "Mudar escolhas", "Изменить выбор", "Ändra val", "เปลี่ยนตัวเลือก", "Seçimleri değiştir", "Đổi lựa chọn", "更改选择", "更改選擇"],
"ai.done": ["Close", "إغلاق", "Luk", "Schließen", "Cerrar", "Fermer", "बंद करें", "Tutup", "Chiudi", "閉じる", "닫기", "Lukk", "Sluit", "Zamknij", "Fechar", "Закрыть", "Stäng", "ปิด", "Kapat", "Đóng", "关闭", "關閉"],
"ai.retry": ["Try again", "حاول مجددًا", "Prøv igen", "Erneut versuchen", "Reintentar", "Réessayer", "फिर कोशिश करें", "Coba lagi", "Riprova", "再試行", "다시 시도", "Prøv igjen", "Probeer opnieuw", "Spróbuj ponownie", "Tentar de novo", "Повторить", "Försök igen", "ลองอีกครั้ง", "Tekrar dene", "Thử lại", "重试", "再試一次"],
"ai.goPro": ["Get Pro", "احصل على Pro", "Få Pro", "Pro holen", "Obtener Pro", "Passer à Pro", "Pro लें", "Dapatkan Pro", "Passa a Pro", "Proにする", "Pro 받기", "Få Pro", "Neem Pro", "Przejdź na Pro", "Assinar Pro", "Получить Pro", "Skaffa Pro", "รับ Pro", "Pro’ya geç", "Nâng cấp Pro", "获取 Pro", "取得 Pro"],
"ai.a11y.result": ["Generated wallpaper on the Lock Screen", "الخلفية المُنشأة على شاشة القفل", "Lavet baggrund på låseskærmen", "Erstellter Hintergrund auf dem Sperrbildschirm", "Fondo creado en la pantalla de bloqueo", "Fond d’écran créé sur l’écran verrouillé", "लॉक स्क्रीन पर बना वॉलपेपर", "Wallpaper buatan di Layar Kunci", "Sfondo creato sulla schermata di blocco", "ロック画面に表示した作成済みの壁紙", "잠금 화면의 생성된 배경화면", "Laget bakgrunn på låseskjermen", "Gemaakte achtergrond op het toegangsscherm", "Utworzona tapeta na ekranie blokady", "Fundo criado na Tela Bloqueada", "Созданные обои на экране блокировки", "Skapad bakgrund på låsskärmen", "ภาพพื้นหลังที่สร้างบนหน้าจอล็อก", "Kilit ekranında oluşturulan duvar kâğıdı", "Hình nền đã tạo trên Màn hình khóa", "锁定屏幕上的生成壁纸", "鎖定畫面上的產生背景圖片"],
"ai.error.offline.title": ["You’re offline", "أنت غير متصل", "Du er offline", "Du bist offline", "Sin conexión", "Tu es hors ligne", "आप ऑफ़लाइन हैं", "Anda sedang offline", "Sei offline", "オフラインです", "오프라인 상태입니다", "Du er frakoblet", "Je bent offline", "Jesteś offline", "Você está off-line", "Нет подключения", "Du är offline", "คุณออฟไลน์อยู่", "Çevrimdışısın", "Bạn đang ngoại tuyến", "你处于离线状态", "你目前離線"],
"ai.error.offline.detail": ["Connect to the internet to create a wallpaper.", "اتصل بالإنترنت لإنشاء خلفية.", "Opret forbindelse til internettet for at lave en baggrund.", "Verbinde dich mit dem Internet, um einen Hintergrund zu erstellen.", "Conéctate a internet para crear un fondo.", "Connecte-toi à Internet pour créer un fond d’écran.", "वॉलपेपर बनाने के लिए इंटरनेट से जुड़ें।", "Sambungkan ke internet untuk membuat wallpaper.", "Connettiti a internet per creare uno sfondo.", "壁紙を作成するにはインターネットに接続してください。", "배경화면을 만들려면 인터넷에 연결하세요.", "Koble til internett for å lage en bakgrunn.", "Maak verbinding met internet om een achtergrond te maken.", "Połącz się z internetem, aby utworzyć tapetę.", "Conecte-se à internet para criar um fundo.", "Подключитесь к интернету, чтобы создать обои.", "Anslut till internet för att skapa en bakgrund.", "เชื่อมต่ออินเทอร์เน็ตเพื่อสร้างภาพพื้นหลัง", "Duvar kâğıdı oluşturmak için internete bağlan.", "Kết nối internet để tạo hình nền.", "连接互联网后即可生成壁纸。", "連線至網際網路即可產生背景圖片。"],
"ai.error.busy.title": ["AI Studio is busy", "الاستوديو مشغول", "AI-studiet har travlt", "KI-Studio ist ausgelastet", "El estudio está ocupado", "Le studio est occupé", "AI स्टूडियो व्यस्त है", "Studio AI sedang sibuk", "Lo studio è occupato", "AIスタジオが混み合っています", "AI 스튜디오가 혼잡합니다", "AI-studioet er opptatt", "AI-studio is druk", "Studio AI jest zajęte", "O estúdio está ocupado", "ИИ-студия перегружена", "AI-studion är upptagen", "สตูดิโอ AI ไม่ว่าง", "AI Stüdyo şu an yoğun", "Studio AI đang bận", "AI 工作室繁忙", "AI 工作室忙碌中"],
"ai.error.busy.detail": ["Many people are creating right now. Please try again a little later.", "الكثيرون يُنشئون الآن. حاول مرة أخرى بعد قليل.", "Mange laver baggrunde lige nu. Prøv igen lidt senere.", "Gerade erstellen sehr viele. Bitte versuche es etwas später erneut.", "Mucha gente está creando ahora. Inténtalo de nuevo más tarde.", "Beaucoup de monde crée en ce moment. Réessaie un peu plus tard.", "अभी बहुत लोग बना रहे हैं। कृपया थोड़ी देर बाद कोशिश करें।", "Banyak orang sedang membuat. Coba lagi sebentar lagi.", "Molte persone stanno creando ora. Riprova tra poco.", "ただいま混み合っています。しばらくしてからお試しください。", "지금 많은 분이 이용 중입니다. 잠시 후 다시 시도하세요.", "Mange lager bakgrunner nå. Prøv igjen litt senere.", "Veel mensen maken nu iets. Probeer het later opnieuw.", "Wiele osób tworzy teraz tapety. Spróbuj ponownie za chwilę.", "Muita gente está criando agora. Tente de novo mais tarde.", "Сейчас слишком много запросов. Попробуйте чуть позже.", "Många skapar just nu. Försök igen lite senare.", "ขณะนี้มีผู้ใช้จำนวนมาก โปรดลองอีกครั้งในภายหลัง", "Şu an çok kişi oluşturuyor. Biraz sonra tekrar dene.", "Đang có nhiều người tạo. Vui lòng thử lại sau ít phút.", "当前使用人数较多，请稍后再试。", "目前使用人數較多，請稍後再試。"],
"ai.error.quota.title": ["You’ve used your free wallpapers", "استخدمت خلفياتك المجانية", "Du har brugt dine gratis baggrunde", "Deine kostenlosen Hintergründe sind aufgebraucht", "Has usado tus fondos gratis", "Tu as utilisé tes fonds gratuits", "आपने अपने मुफ़्त वॉलपेपर इस्तेमाल कर लिए", "Wallpaper gratis Anda sudah terpakai", "Hai usato gli sfondi gratis", "無料の壁紙を使い切りました", "무료 배경화면을 모두 사용했습니다", "Du har brukt gratisbakgrunnene dine", "Je gratis achtergronden zijn op", "Wykorzystano darmowe tapety", "Você usou seus fundos grátis", "Бесплатные обои закончились", "Du har använt dina gratis bakgrunder", "คุณใช้ภาพฟรีครบแล้ว", "Ücretsiz duvar kâğıtlarını kullandın", "Bạn đã dùng hết hình nền miễn phí", "免费壁纸已用完", "免費背景圖片已用完"],
"ai.error.quota.detail": ["Pro adds new AI wallpapers every month.", "يضيف Pro خلفيات ذكاء اصطناعي جديدة كل شهر.", "Pro giver nye AI-baggrunde hver måned.", "Mit Pro bekommst du jeden Monat neue KI-Hintergründe.", "Pro te da nuevos fondos con IA cada mes.", "Pro t’offre de nouveaux fonds IA chaque mois.", "Pro हर महीने नए AI वॉलपेपर देता है।", "Pro memberi wallpaper AI baru setiap bulan.", "Pro ti dà nuovi sfondi IA ogni mese.", "Proなら毎月新しいAI壁紙を作れます。", "Pro로 매달 새 AI 배경화면을 만들 수 있습니다.", "Pro gir nye AI-bakgrunner hver måned.", "Met Pro krijg je elke maand nieuwe AI-achtergronden.", "Pro daje nowe tapety AI co miesiąc.", "O Pro dá novos fundos com IA todo mês.", "С Pro — новые ИИ-обои каждый месяц.", "Pro ger nya AI-bakgrunder varje månad.", "Pro ให้ภาพพื้นหลัง AI ใหม่ทุกเดือน", "Pro ile her ay yeni yapay zekâ duvar kâğıtları.", "Pro cho bạn hình nền AI mới mỗi tháng.", "Pro 每月提供新的 AI 壁纸。", "Pro 每月提供新的 AI 背景圖片。"],
"ai.error.limit.title": ["Monthly limit reached", "بلغت الحد الشهري", "Månedens grænse er nået", "Monatslimit erreicht", "Límite mensual alcanzado", "Limite mensuelle atteinte", "मासिक सीमा पूरी हुई", "Batas bulanan tercapai", "Limite mensile raggiunto", "今月の上限に達しました", "이번 달 한도에 도달했습니다", "Månedsgrensen er nådd", "Maandlimiet bereikt", "Osiągnięto limit miesięczny", "Limite mensal atingido", "Месячный лимит исчерпан", "Månadsgränsen är nådd", "ครบโควตารายเดือนแล้ว", "Aylık sınıra ulaşıldı", "Đã đạt giới hạn tháng", "已达到本月上限", "已達本月上限"],
"ai.error.limit.detail": ["Your allowance renews on %@.", "يتجدد رصيدك في %@.", "Din kvote fornyes den %@.", "Dein Kontingent erneuert sich am %@.", "Tu cupo se renueva el %@.", "Ton quota se renouvelle le %@.", "आपकी सीमा %@ को फिर शुरू होगी।", "Kuota Anda diperbarui pada %@.", "La tua quota si rinnova il %@.", "%@に再びご利用いただけます。", "%@에 한도가 갱신됩니다.", "Kvoten fornyes %@.", "Je tegoed wordt vernieuwd op %@.", "Limit odnowi się %@.", "Sua cota renova em %@.", "Лимит обновится %@.", "Din kvot förnyas %@.", "โควตาจะต่ออายุวันที่ %@", "Hakkın %@ tarihinde yenilenir.", "Lượt của bạn sẽ được làm mới vào %@.", "额度将于%@恢复。", "額度將於%@恢復。"],
"ai.error.failed.title": ["Something went wrong", "حدث خطأ ما", "Noget gik galt", "Etwas ist schiefgelaufen", "Algo salió mal", "Un problème est survenu", "कुछ गलत हो गया", "Terjadi kesalahan", "Qualcosa è andato storto", "問題が発生しました", "문제가 발생했습니다", "Noe gikk galt", "Er ging iets mis", "Coś poszło nie tak", "Algo deu errado", "Что-то пошло не так", "Något gick fel", "เกิดข้อผิดพลาด", "Bir sorun oluştu", "Đã xảy ra lỗi", "出了点问题", "發生問題"],
"ai.error.failed.detail": ["This try didn’t count. Please try again.", "لم تُحتسب هذه المحاولة. حاول مرة أخرى.", "Dette forsøg talte ikke med. Prøv igen.", "Dieser Versuch wurde nicht angerechnet. Bitte versuche es erneut.", "Este intento no contó. Inténtalo de nuevo.", "Cet essai n’a pas été décompté. Réessaie.", "यह प्रयास गिना नहीं गया। कृपया फिर कोशिश करें।", "Percobaan ini tidak dihitung. Coba lagi.", "Questo tentativo non è stato conteggiato. Riprova.", "今回の分はカウントされていません。もう一度お試しください。", "이번 시도는 차감되지 않았습니다. 다시 시도하세요.", "Dette forsøket ble ikke telt. Prøv igjen.", "Deze poging telde niet mee. Probeer het opnieuw.", "Ta próba nie została policzona. Spróbuj ponownie.", "Esta tentativa não contou. Tente de novo.", "Эта попытка не засчитана. Попробуйте ещё раз.", "Det här försöket räknades inte. Försök igen.", "ครั้งนี้ไม่นับโควตา โปรดลองอีกครั้ง", "Bu deneme sayılmadı. Lütfen tekrar dene.", "Lần này không bị tính. Vui lòng thử lại.", "本次不计入额度，请重试。", "本次不計入額度，請再試一次。"],
"ai.error.unavailable.title": ["AI Studio is coming soon", "استوديو الذكاء الاصطناعي قادم قريبًا", "AI-studiet kommer snart", "KI-Studio kommt bald", "El estudio IA llega pronto", "Le studio IA arrive bientôt", "AI स्टूडियो जल्द आ रहा है", "Studio AI segera hadir", "Lo studio IA arriva presto", "AIスタジオはまもなく登場", "AI 스튜디오가 곧 제공됩니다", "AI-studioet kommer snart", "AI-studio komt binnenkort", "Studio AI już wkrótce", "O estúdio IA chega em breve", "ИИ-студия скоро появится", "AI-studion kommer snart", "สตูดิโอ AI จะมาเร็วๆ นี้", "AI Stüdyo çok yakında", "Studio AI sắp ra mắt", "AI 工作室即将推出", "AI 工作室即將推出"],
"ai.error.unavailable.detail": ["It isn’t switched on in this version yet.", "لم يتم تفعيله في هذا الإصدار بعد.", "Den er endnu ikke slået til i denne version.", "Es ist in dieser Version noch nicht aktiviert.", "Aún no está activado en esta versión.", "Il n’est pas encore activé dans cette version.", "यह इस संस्करण में अभी चालू नहीं है।", "Fitur ini belum aktif di versi ini.", "Non è ancora attivo in questa versione.", "このバージョンではまだ利用できません。", "이 버전에서는 아직 사용할 수 없습니다.", "Den er ikke slått på i denne versjonen ennå.", "Het staat in deze versie nog niet aan.", "W tej wersji nie jest jeszcze włączone.", "Ainda não está ativado nesta versão.", "В этой версии она ещё не включена.", "Den är inte aktiverad i den här versionen än.", "ยังไม่เปิดใช้ในเวอร์ชันนี้", "Bu sürümde henüz açık değil.", "Tính năng chưa được bật trong phiên bản này.", "此版本尚未开放。", "此版本尚未開放。"],
"ai.error.photos": ["Allow ScreenMotion to add photos in Settings to save.", "اسمح لـ ScreenMotion بإضافة الصور من الإعدادات للحفظ.", "Tillad ScreenMotion at tilføje fotos i Indstillinger for at gemme.", "Erlaube ScreenMotion in den Einstellungen, Fotos hinzuzufügen.", "Permite que ScreenMotion añada fotos en Ajustes para guardar.", "Autorise ScreenMotion à ajouter des photos dans Réglages.", "सहेजने के लिए सेटिंग्स में ScreenMotion को फ़ोटो जोड़ने दें।", "Izinkan ScreenMotion menambah foto di Pengaturan untuk menyimpan.", "Consenti a ScreenMotion di aggiungere foto in Impostazioni.", "保存するには「設定」でScreenMotionに写真の追加を許可してください。", "저장하려면 설정에서 ScreenMotion의 사진 추가를 허용하세요.", "Gi ScreenMotion tilgang til å legge til bilder i Innstillinger.", "Sta ScreenMotion toe foto’s toe te voegen in Instellingen.", "Zezwól ScreenMotion na dodawanie zdjęć w Ustawieniach.", "Permita que o ScreenMotion adicione fotos nos Ajustes.", "Разрешите ScreenMotion добавлять фото в Настройках.", "Tillåt ScreenMotion att lägga till bilder i Inställningar.", "อนุญาตให้ ScreenMotion เพิ่มรูปภาพในการตั้งค่าเพื่อบันทึก", "Kaydetmek için Ayarlar’da ScreenMotion’ın fotoğraf eklemesine izin ver.", "Cho phép ScreenMotion thêm ảnh trong Cài đặt để lưu.", "请在“设置”中允许 ScreenMotion 添加照片。", "請在「設定」中允許 ScreenMotion 加入照片。"],

# Subjects
"ai.subject.mountains": ["Mountains", "جبال", "Bjerge", "Berge", "Montañas", "Montagnes", "पहाड़", "Pegunungan", "Montagne", "山々", "산", "Fjell", "Bergen", "Góry", "Montanhas", "Горы", "Berg", "ภูเขา", "Dağlar", "Núi non", "群山", "群山"],
"ai.subject.ocean": ["Ocean wave", "موجة المحيط", "Havbølge", "Meereswelle", "Ola", "Vague", "समुद्री लहर", "Ombak", "Onda", "海の波", "파도", "Havbølge", "Golf", "Fala", "Onda", "Волна", "Havsvåg", "คลื่นทะเล", "Dalga", "Sóng biển", "海浪", "海浪"],
"ai.subject.forest": ["Forest", "غابة", "Skov", "Wald", "Bosque", "Forêt", "जंगल", "Hutan", "Foresta", "森", "숲", "Skog", "Bos", "Las", "Floresta", "Лес", "Skog", "ป่า", "Orman", "Rừng", "森林", "森林"],
"ai.subject.nebula": ["Nebula", "سديم", "Tåge", "Nebel", "Nebulosa", "Nébuleuse", "नीहारिका", "Nebula", "Nebulosa", "星雲", "성운", "Stjernetåke", "Nevel", "Mgławica", "Nebulosa", "Туманность", "Nebulosa", "เนบิวลา", "Bulutsu", "Tinh vân", "星云", "星雲"],
"ai.subject.city": ["Future city", "مدينة المستقبل", "Fremtidsby", "Zukunftsstadt", "Ciudad futura", "Ville future", "भविष्य का शहर", "Kota masa depan", "Città futura", "未来都市", "미래 도시", "Fremtidsby", "Toekomststad", "Miasto przyszłości", "Cidade futura", "Город будущего", "Framtidsstad", "เมืองแห่งอนาคต", "Gelecek şehri", "Thành phố tương lai", "未来城市", "未來城市"],
"ai.subject.desert": ["Dunes", "كثبان", "Klitter", "Dünen", "Dunas", "Dunes", "रेत के टीले", "Bukit pasir", "Dune", "砂丘", "사구", "Sanddyner", "Duinen", "Wydmy", "Dunas", "Дюны", "Dyner", "เนินทราย", "Kum tepeleri", "Đồi cát", "沙丘", "沙丘"],
"ai.subject.aurora": ["Aurora", "الشفق القطبي", "Nordlys", "Polarlicht", "Aurora", "Aurore", "ध्रुवीय ज्योति", "Aurora", "Aurora", "オーロラ", "오로라", "Nordlys", "Noorderlicht", "Zorza", "Aurora", "Северное сияние", "Norrsken", "แสงเหนือ", "Kutup ışığı", "Cực quang", "极光", "極光"],
"ai.subject.blossoms": ["Blossoms", "أزهار", "Blomster", "Blüten", "Flores", "Fleurs", "फूल", "Bunga", "Fiori", "花", "꽃", "Blomster", "Bloesem", "Kwiaty", "Flores", "Цветение", "Blommor", "ดอกไม้บาน", "Çiçekler", "Hoa nở", "繁花", "繁花"],
"ai.subject.jellyfish": ["Jellyfish", "قناديل البحر", "Vandmænd", "Quallen", "Medusas", "Méduses", "जेलीफ़िश", "Ubur-ubur", "Meduse", "クラゲ", "해파리", "Maneter", "Kwallen", "Meduzy", "Águas-vivas", "Медузы", "Maneter", "แมงกะพรุน", "Denizanası", "Sứa", "水母", "水母"],
"ai.subject.crystals": ["Crystals", "بلورات", "Krystaller", "Kristalle", "Cristales", "Cristaux", "क्रिस्टल", "Kristal", "Cristalli", "クリスタル", "크리스털", "Krystaller", "Kristallen", "Kryształy", "Cristais", "Кристаллы", "Kristaller", "คริสตัล", "Kristaller", "Pha lê", "水晶", "水晶"],
"ai.subject.fox": ["Fox", "ثعلب", "Ræv", "Fuchs", "Zorro", "Renard", "लोमड़ी", "Rubah", "Volpe", "キツネ", "여우", "Rev", "Vos", "Lis", "Raposa", "Лиса", "Räv", "จิ้งจอก", "Tilki", "Cáo", "狐狸", "狐狸"],
"ai.subject.planet": ["Ringed planet", "كوكب بحلقات", "Ringplanet", "Ringplanet", "Planeta con anillos", "Planète à anneaux", "छल्लेदार ग्रह", "Planet bercincin", "Pianeta con anelli", "環のある惑星", "고리 행성", "Ringplanet", "Ringplaneet", "Planeta z pierścieniami", "Planeta com anéis", "Планета с кольцами", "Ringplanet", "ดาวเคราะห์มีวงแหวน", "Halkalı gezegen", "Hành tinh có vành", "环形行星", "環狀行星"],
"ai.subject.waterfall": ["Waterfall", "شلال", "Vandfald", "Wasserfall", "Cascada", "Cascade", "झरना", "Air terjun", "Cascata", "滝", "폭포", "Foss", "Waterval", "Wodospad", "Cachoeira", "Водопад", "Vattenfall", "น้ำตก", "Şelale", "Thác nước", "瀑布", "瀑布"],
"ai.subject.koi": ["Koi pond", "بركة الكوي", "Koidam", "Koiteich", "Estanque koi", "Bassin de koï", "कोई तालाब", "Kolam koi", "Laghetto koi", "鯉の池", "잉어 연못", "Koidam", "Koivijver", "Staw z karpiami koi", "Lago de carpas", "Пруд с карпами кои", "Koidamm", "บ่อปลาคาร์ป", "Koi havuzu", "Ao cá koi", "锦鲤池", "錦鯉池"],

# Styles
"ai.style.photo": ["Photo", "صورة", "Foto", "Foto", "Foto", "Photo", "फ़ोटो", "Foto", "Foto", "写真", "사진", "Foto", "Foto", "Zdjęcie", "Foto", "Фото", "Foto", "ภาพถ่าย", "Fotoğraf", "Ảnh chụp", "照片", "照片"],
"ai.style.painting": ["Oil painting", "لوحة زيتية", "Oliemaleri", "Ölgemälde", "Óleo", "Peinture à l’huile", "तैल चित्र", "Lukisan cat minyak", "Pittura a olio", "油絵", "유화", "Oljemaleri", "Olieverf", "Obraz olejny", "Pintura a óleo", "Масло", "Oljemålning", "ภาพสีน้ำมัน", "Yağlı boya", "Tranh sơn dầu", "油画", "油畫"],
"ai.style.watercolor": ["Watercolor", "ألوان مائية", "Akvarel", "Aquarell", "Acuarela", "Aquarelle", "जलरंग", "Cat air", "Acquerello", "水彩", "수채화", "Akvarell", "Aquarel", "Akwarela", "Aquarela", "Акварель", "Akvarell", "สีน้ำ", "Suluboya", "Màu nước", "水彩", "水彩"],
"ai.style.anime": ["Anime", "أنمي", "Anime", "Anime", "Anime", "Anime", "एनीमे", "Anime", "Anime", "アニメ", "애니메이션", "Anime", "Anime", "Anime", "Anime", "Аниме", "Anime", "อนิเมะ", "Anime", "Anime", "动漫", "動漫"],
"ai.style.lowpoly": ["Low poly", "مضلعات", "Low poly", "Low Poly", "Low poly", "Low poly", "लो पॉली", "Low poly", "Low poly", "ローポリ", "로우 폴리", "Low poly", "Low poly", "Low poly", "Low poly", "Лоу-поли", "Low poly", "โลว์โพลี", "Low poly", "Low poly", "低多边形", "低多邊形"],
"ai.style.papercut": ["Paper cut", "قصاصات ورق", "Papirklip", "Scherenschnitt", "Papel recortado", "Papier découpé", "पेपर कट", "Potongan kertas", "Carta ritagliata", "切り絵", "페이퍼 컷", "Papirklipp", "Papierknipwerk", "Wycinanka", "Papel recortado", "Вырезки из бумаги", "Papperssnitt", "ตัดกระดาษ", "Kâğıt kesme", "Cắt giấy", "剪纸", "剪紙"],
"ai.style.minimal": ["Minimal", "بسيط", "Minimal", "Minimal", "Minimalista", "Minimal", "मिनिमल", "Minimalis", "Minimal", "ミニマル", "미니멀", "Minimal", "Minimaal", "Minimalizm", "Minimalista", "Минимализм", "Minimal", "มินิมอล", "Minimal", "Tối giản", "极简", "極簡"],
"ai.style.synthwave": ["Synthwave", "سينثويف", "Synthwave", "Synthwave", "Synthwave", "Synthwave", "सिंथवेव", "Synthwave", "Synthwave", "シンセウェーブ", "신스웨이브", "Synthwave", "Synthwave", "Synthwave", "Synthwave", "Синтвейв", "Synthwave", "ซินธ์เวฟ", "Synthwave", "Synthwave", "合成波", "合成波"],

# Moods
"ai.mood.calm": ["Calm", "هادئ", "Rolig", "Ruhig", "Sereno", "Calme", "शांत", "Tenang", "Calmo", "穏やか", "고요함", "Rolig", "Rustig", "Spokój", "Calmo", "Спокойное", "Lugn", "สงบ", "Sakin", "Bình yên", "宁静", "寧靜"],
"ai.mood.dreamy": ["Dreamy", "حالم", "Drømmende", "Verträumt", "Soñador", "Rêveur", "स्वप्निल", "Seperti mimpi", "Sognante", "幻想的", "몽환적", "Drømmende", "Dromerig", "Marzycielski", "Sonhador", "Мечтательное", "Drömsk", "ฝันละมุน", "Rüya gibi", "Mộng mơ", "梦幻", "夢幻"],
"ai.mood.dramatic": ["Dramatic", "درامي", "Dramatisk", "Dramatisch", "Dramático", "Dramatique", "नाटकीय", "Dramatis", "Drammatico", "ドラマチック", "극적", "Dramatisk", "Dramatisch", "Dramatyczny", "Dramático", "Драматичное", "Dramatisk", "ดราม่า", "Dramatik", "Kịch tính", "戏剧化", "戲劇化"],
"ai.mood.vibrant": ["Vibrant", "نابض بالحياة", "Livlig", "Lebendig", "Vibrante", "Éclatant", "जीवंत", "Cerah", "Vivace", "鮮やか", "선명함", "Livlig", "Levendig", "Żywy", "Vibrante", "Яркое", "Livfull", "สดใส", "Canlı", "Rực rỡ", "鲜艳", "鮮豔"],
"ai.mood.mysterious": ["Mysterious", "غامض", "Mystisk", "Geheimnisvoll", "Misterioso", "Mystérieux", "रहस्यमय", "Misterius", "Misterioso", "ミステリアス", "신비로움", "Mystisk", "Mysterieus", "Tajemniczy", "Misterioso", "Загадочное", "Mystisk", "ลึกลับ", "Gizemli", "Bí ẩn", "神秘", "神秘"],
"ai.mood.golden": ["Golden hour", "الساعة الذهبية", "Gyldne time", "Goldene Stunde", "Hora dorada", "Heure dorée", "गोल्डन आवर", "Jam emas", "Ora d’oro", "ゴールデンアワー", "골든 아워", "Gyllen time", "Gouden uur", "Złota godzina", "Hora dourada", "Золотой час", "Gyllene timmen", "แสงยามเย็น", "Altın saat", "Giờ vàng", "黄金时刻", "黃金時刻"],
"ai.mood.midnight": ["Midnight", "منتصف الليل", "Midnat", "Mitternacht", "Medianoche", "Minuit", "आधी रात", "Tengah malam", "Mezzanotte", "真夜中", "자정", "Midnatt", "Middernacht", "Północ", "Meia-noite", "Полночь", "Midnatt", "เที่ยงคืน", "Gece yarısı", "Nửa đêm", "午夜", "午夜"],
}

for key, values in ROWS.items():
    if len(values) != len(LOCALES):
        raise SystemExit(f"{key}: {len(values)} values for {len(LOCALES)} locales")
    if key.startswith("ai.allowance.") and not all("%1$lld" in v and "%2$lld" in v for v in values):
        raise SystemExit(f"{key}: every locale needs %1$lld and %2$lld")
    if key == "ai.error.limit.detail" and not all(v.count("%@") == 1 for v in values):
        raise SystemExit(f"{key}: every locale needs one %@")
for index, locale in enumerate(LOCALES):
    path = root / "localization" / f"{locale}.json"
    data = json.loads(path.read_text())
    for key, values in ROWS.items():
        data[key] = values[index]
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
print(f"{len(ROWS)} keys x {len(LOCALES)} locales")
