#!/usr/bin/env python3
"""Rewrite What's New and the promotional text of metadata/version/1.0.5 for the expanded 1.0.5:
4K wallpaper library, AI Studio, Dynamic Island art and the new Live Photo format with its motion check.

    python3 scripts/m7d-metadata.py

Local preparation only; applying to App Store Connect is a separate approved `asc metadata apply`.
`whatsNew`, `promotionalText` and the description's icon-pack line change; keywords and URLs stay as they are. The closing
"fixes" line is reused from 1.0.4. The motion bullet says only what is true today: the format is new, and the app
asks and offers another version. It claims nothing about whether the format moves. Idempotent.
"""
import json
from pathlib import Path

base = Path(__file__).resolve().parent.parent / "metadata/version"
previous, target = base / "1.0.4", base / "1.0.5"

# promo (<=170), then bullets: library, AI Studio, island, live format + check, earlier work (shortened).
T = {
"en-US": ("New: a 4K wallpaper library with a free wallpaper every day, AI Studio and Dynamic Island art. Plus Live Photo wallpapers that move on your Lock Screen.", [
  "A 4K wallpaper library with a new free wallpaper every day.",
  "AI Studio: make your own wallpaper from guided choices (Pro).",
  "Dynamic Island accessories for your wallpapers.",
  "Live wallpapers are now saved in a new format. The app asks whether yours moved and offers another version if it didn’t.",
  "A new Pro page, a reminder before a free trial ends, and clear setup steps."]),
"ar-SA": ("جديد: مكتبة خلفيات 4K مع خلفية مجانية كل يوم، وAI Studio، وفن Dynamic Island. وخلفيات Live Photo تتحرك على شاشة القفل.", [
  "مكتبة خلفيات 4K مع خلفية جديدة مجانية كل يوم.",
  "AI Studio: اصنع خلفيتك من اختيارات موجّهة (Pro).",
  "زينة حول Dynamic Island لخلفياتك.",
  "تُحفظ الخلفيات الحية الآن بتنسيق جديد. يسألك التطبيق إن كانت خلفيتك قد تحركت، ويعرض نسخة أخرى إن لم تتحرك.",
  "صفحة Pro جديدة، وتذكير قبل انتهاء التجربة المجانية، وخطوات إعداد واضحة."]),
"da": ("Nyt: et 4K-baggrundsbibliotek med en gratis baggrund hver dag, AI Studio og Dynamic Island-kunst. Plus Live Photo-baggrunde, der bevæger sig på låseskærmen.", [
  "Et 4K-baggrundsbibliotek med en ny gratis baggrund hver dag.",
  "AI Studio: lav din egen baggrund ud fra guidede valg (Pro).",
  "Dynamic Island-pynt til dine baggrunde.",
  "Levende baggrunde gemmes nu i et nyt format. Appen spørger, om din bevægede sig, og tilbyder en anden version, hvis den ikke gjorde.",
  "En ny Pro-side, en påmindelse før en gratis prøveperiode slutter, og tydelige opsætningstrin."]),
"de-DE": ("Neu: eine 4K-Bibliothek mit einem Gratis-Hintergrund jeden Tag, AI Studio und Dynamic-Island-Kunst. Dazu Live Photos, die sich auf dem Sperrbildschirm bewegen.", [
  "Eine 4K-Hintergrundbibliothek mit jeden Tag einem neuen Gratis-Hintergrund.",
  "AI Studio: Gestalte deinen eigenen Hintergrund aus geführten Vorschlägen (Pro).",
  "Dynamic-Island-Accessoires für deine Hintergründe.",
  "Live-Hintergründe werden jetzt in einem neuen Format gesichert. Die App fragt, ob sich deiner bewegt hat, und bietet sonst eine andere Version an.",
  "Eine neue Pro-Seite, eine Erinnerung vor dem Ende einer Gratis-Testphase und klare Einrichtungsschritte."]),
"es-ES": ("Novedad: biblioteca de fondos 4K con un fondo gratis cada día, AI Studio y arte para la Dynamic Island. Y fondos Live Photo que se mueven en tu pantalla bloqueada.", [
  "Una biblioteca de fondos 4K con un fondo nuevo gratis cada día.",
  "AI Studio: crea tu propio fondo a partir de opciones guiadas (Pro).",
  "Accesorios para la Dynamic Island en tus fondos.",
  "Los fondos animados ahora se guardan en un formato nuevo. La app te pregunta si el tuyo se movió y, si no, te ofrece otra versión.",
  "Una nueva página Pro, un recordatorio antes de que termine una prueba gratuita y pasos de configuración claros."]),
"fr-FR": ("Nouveau : une bibliothèque 4K avec un fond gratuit chaque jour, AI Studio et l’art Dynamic Island. Et des Live Photos qui bougent sur l’écran verrouillé.", [
  "Une bibliothèque de fonds d’écran 4K avec un nouveau fond gratuit chaque jour.",
  "AI Studio : crée ton propre fond d’écran à partir de choix guidés (Pro).",
  "Des accessoires Dynamic Island pour tes fonds d’écran.",
  "Les fonds animés sont maintenant enregistrés dans un nouveau format. L’app te demande si le tien a bougé et te propose une autre version sinon.",
  "Une nouvelle page Pro, un rappel avant la fin d’un essai gratuit et des étapes de configuration claires."]),
"hi": ("नया: हर दिन एक मुफ़्त वॉलपेपर वाली 4K लाइब्रेरी, AI Studio और Dynamic Island आर्ट। साथ में Live Photo वॉलपेपर जो लॉक स्क्रीन पर चलते हैं।", [
  "4K वॉलपेपर लाइब्रेरी, जिसमें हर दिन एक नया मुफ़्त वॉलपेपर।",
  "AI Studio: दिए गए विकल्पों से अपना वॉलपेपर बनाएँ (Pro)।",
  "आपके वॉलपेपर के लिए Dynamic Island एक्सेसरी।",
  "लाइव वॉलपेपर अब एक नए फ़ॉर्मैट में सहेजे जाते हैं। ऐप पूछता है कि आपका वॉलपेपर चला या नहीं, और न चलने पर दूसरा वर्शन देता है।",
  "नया Pro पेज, मुफ़्त ट्रायल खत्म होने से पहले रिमाइंडर, और साफ़ सेटअप चरण।"]),
"id": ("Baru: pustaka wallpaper 4K dengan wallpaper gratis setiap hari, AI Studio, dan seni Dynamic Island. Plus wallpaper Live Photo yang bergerak di Layar Kunci.", [
  "Pustaka wallpaper 4K dengan wallpaper gratis baru setiap hari.",
  "AI Studio: buat wallpaper Anda sendiri dari pilihan terpandu (Pro).",
  "Aksesori Dynamic Island untuk wallpaper Anda.",
  "Wallpaper hidup kini disimpan dalam format baru. App menanyakan apakah wallpaper Anda bergerak dan menawarkan versi lain jika tidak.",
  "Halaman Pro baru, pengingat sebelum uji coba gratis berakhir, dan langkah penyiapan yang jelas."]),
"it": ("Novità: libreria di sfondi 4K con uno sfondo gratis ogni giorno, AI Studio e arte per la Dynamic Island. E sfondi Live Photo che si muovono sulla schermata di blocco.", [
  "Una libreria di sfondi 4K con un nuovo sfondo gratis ogni giorno.",
  "AI Studio: crea il tuo sfondo da scelte guidate (Pro).",
  "Accessori per la Dynamic Island sui tuoi sfondi.",
  "Gli sfondi animati ora vengono salvati in un nuovo formato. L’app ti chiede se il tuo si è mosso e, se no, ti offre un’altra versione.",
  "Una nuova pagina Pro, un promemoria prima della fine di una prova gratuita e passaggi di configurazione chiari."]),
"ja": ("新機能：毎日1枚無料の壁紙がある4Kライブラリ、AI Studio、Dynamic Islandアート。ロック画面で動くLive Photos壁紙も。", [
  "毎日新しい無料壁紙が届く4K壁紙ライブラリ。",
  "AI Studio：ガイドに沿った選択から自分だけの壁紙を作成（Pro）。",
  "壁紙に添えるDynamic Islandアクセサリ。",
  "動く壁紙は新しい形式で保存されるようになりました。動いたかどうかをアプリが確認し、動かなければ別のバージョンを用意します。",
  "新しいProページ、無料トライアル終了前のリマインダー、わかりやすい設定手順。"]),
"ko": ("새 기능: 매일 무료 배경화면이 있는 4K 라이브러리, AI Studio, Dynamic Island 아트. 잠금 화면에서 움직이는 Live Photo 배경화면까지.", [
  "매일 새 무료 배경화면이 올라오는 4K 배경화면 라이브러리.",
  "AI Studio: 안내된 선택지로 나만의 배경화면 만들기(Pro).",
  "배경화면을 위한 Dynamic Island 액세서리.",
  "라이브 배경화면이 이제 새 형식으로 저장됩니다. 앱이 움직였는지 묻고, 움직이지 않았다면 다른 버전을 제공합니다.",
  "새로운 Pro 페이지, 무료 체험 종료 전 알림, 명확한 설정 단계."]),
"nl-NL": ("Nieuw: een 4K-bibliotheek met elke dag een gratis achtergrond, AI Studio en Dynamic Island-kunst. Plus Live Photo-achtergronden die bewegen op je toegangsscherm.", [
  "Een 4K-achtergrondbibliotheek met elke dag een nieuwe gratis achtergrond.",
  "AI Studio: maak je eigen achtergrond met begeleide keuzes (Pro).",
  "Dynamic Island-accessoires voor je achtergronden.",
  "Bewegende achtergronden worden nu in een nieuw formaat bewaard. De app vraagt of de jouwe bewoog en biedt anders een andere versie aan.",
  "Een nieuwe Pro-pagina, een herinnering voordat een gratis proefperiode eindigt en duidelijke instelstappen."]),
"no": ("Nytt: et 4K-bibliotek med en gratis bakgrunn hver dag, AI Studio og Dynamic Island-kunst. Pluss Live Photo-bakgrunner som beveger seg på låseskjermen.", [
  "Et 4K-bakgrunnsbibliotek med en ny gratis bakgrunn hver dag.",
  "AI Studio: lag din egen bakgrunn fra veiledede valg (Pro).",
  "Dynamic Island-pynt til bakgrunnene dine.",
  "Levende bakgrunner lagres nå i et nytt format. Appen spør om din beveget seg, og tilbyr en annen versjon hvis den ikke gjorde det.",
  "En ny Pro-side, en påminnelse før en gratis prøveperiode slutter, og tydelige oppsettstrinn."]),
"pl": ("Nowość: biblioteka tapet 4K z darmową tapetą każdego dnia, AI Studio i grafiki do Dynamic Island. Do tego tapety Live Photo, które ruszają się na ekranie blokady.", [
  "Biblioteka tapet 4K z nową darmową tapetą każdego dnia.",
  "AI Studio: stwórz własną tapetę z podpowiadanych opcji (Pro).",
  "Ozdoby wokół Dynamic Island do Twoich tapet.",
  "Żywe tapety zapisują się teraz w nowym formacie. Aplikacja pyta, czy Twoja tapeta się poruszyła, a jeśli nie, proponuje inną wersję.",
  "Nowa strona Pro, przypomnienie przed końcem bezpłatnego okresu próbnego i jasne kroki konfiguracji."]),
"pt-BR": ("Novo: biblioteca de fundos 4K com um fundo grátis todo dia, AI Studio e arte para a Dynamic Island. E fundos Live Photo que se mexem na Tela Bloqueada.", [
  "Uma biblioteca de fundos 4K com um fundo novo grátis todo dia.",
  "AI Studio: crie seu próprio fundo a partir de escolhas guiadas (Pro).",
  "Acessórios da Dynamic Island para seus fundos.",
  "Fundos animados agora são salvos em um novo formato. O app pergunta se o seu se mexeu e, se não, oferece outra versão.",
  "Uma nova página Pro, um lembrete antes do fim de um teste gratuito e passos de configuração claros."]),
"ru": ("Новое: библиотека обоев 4K с бесплатными обоями каждый день, AI Studio и арт для Dynamic Island. А ещё обои Live Photo, которые двигаются на экране блокировки.", [
  "Библиотека обоев 4K: каждый день новые бесплатные обои.",
  "AI Studio: создайте свои обои по подсказанным вариантам (Pro).",
  "Украшения для Dynamic Island на ваших обоях.",
  "Живые обои теперь сохраняются в новом формате. Приложение спросит, двигаются ли ваши обои, и, если нет, предложит другую версию.",
  "Новая страница Pro, напоминание перед концом бесплатного пробного периода и понятные шаги настройки."]),
"sv": ("Nytt: ett 4K-bibliotek med en gratis bakgrund varje dag, AI Studio och Dynamic Island-konst. Plus Live Photo-bakgrunder som rör sig på låsskärmen.", [
  "Ett 4K-bakgrundsbibliotek med en ny gratis bakgrund varje dag.",
  "AI Studio: skapa din egen bakgrund utifrån guidade val (Pro).",
  "Dynamic Island-dekor till dina bakgrunder.",
  "Levande bakgrunder sparas nu i ett nytt format. Appen frågar om din rörde sig och erbjuder en annan version om den inte gjorde det.",
  "En ny Pro-sida, en påminnelse innan en gratis provperiod tar slut och tydliga inställningssteg."]),
"th": ("ใหม่: คลังภาพพื้นหลัง 4K พร้อมภาพฟรีทุกวัน, AI Studio และศิลปะ Dynamic Island รวมถึงภาพพื้นหลัง Live Photo ที่ขยับบนหน้าจอล็อค", [
  "คลังภาพพื้นหลัง 4K พร้อมภาพใหม่ฟรีทุกวัน",
  "AI Studio: สร้างภาพพื้นหลังของคุณเองจากตัวเลือกที่แนะนำ (Pro)",
  "ของตกแต่ง Dynamic Island สำหรับภาพพื้นหลังของคุณ",
  "ภาพพื้นหลังเคลื่อนไหวจะบันทึกในรูปแบบใหม่แล้ว แอปจะถามว่าภาพของคุณขยับหรือไม่ และเสนออีกเวอร์ชันถ้าไม่ขยับ",
  "หน้า Pro ใหม่ การเตือนก่อนช่วงทดลองใช้ฟรีสิ้นสุด และขั้นตอนตั้งค่าที่ชัดเจน"]),
"tr": ("Yeni: her gün ücretsiz bir duvar kâğıdı sunan 4K kütüphane, AI Studio ve Dynamic Island sanatı. Üstelik Kilitli Ekran’da hareket eden Live Photo duvar kâğıtları.", [
  "Her gün yeni bir ücretsiz duvar kâğıdı sunan 4K duvar kâğıdı kütüphanesi.",
  "AI Studio: rehberli seçimlerle kendi duvar kâğıdını oluştur (Pro).",
  "Duvar kâğıtların için Dynamic Island süsleri.",
  "Hareketli duvar kâğıtları artık yeni bir biçimde kaydediliyor. Uygulama seninkinin hareket edip etmediğini sorar, etmediyse başka bir sürüm sunar.",
  "Yeni bir Pro sayfası, ücretsiz deneme bitmeden hatırlatma ve net kurulum adımları."]),
"vi": ("Mới: thư viện hình nền 4K với một hình nền miễn phí mỗi ngày, AI Studio và nghệ thuật Dynamic Island. Cùng hình nền Live Photo chuyển động trên Màn hình khóa.", [
  "Thư viện hình nền 4K với một hình nền mới miễn phí mỗi ngày.",
  "AI Studio: tự tạo hình nền từ các lựa chọn có hướng dẫn (Pro).",
  "Phụ kiện Dynamic Island cho hình nền của bạn.",
  "Hình nền động giờ được lưu ở định dạng mới. Ứng dụng sẽ hỏi hình nền của bạn có chuyển động không và đưa ra một phiên bản khác nếu không.",
  "Trang Pro mới, lời nhắc trước khi dùng thử miễn phí kết thúc và các bước cài đặt rõ ràng."]),
"zh-Hans": ("新功能：4K 墙纸库每天一张免费墙纸，还有 AI Studio 和灵动岛艺术。更有在锁定屏幕上动起来的实况照片墙纸。", [
  "4K 墙纸库，每天一张新的免费墙纸。",
  "AI Studio：通过引导选项制作专属墙纸（Pro）。",
  "为你的墙纸添加灵动岛装饰。",
  "动态墙纸现在以新格式保存。App 会询问你的墙纸是否动了，没动就提供另一个版本。",
  "全新 Pro 页面、免费试用结束前的提醒，以及清晰的设置步骤。"]),
"zh-Hant": ("新功能：4K 背景圖片庫每天一張免費背景圖片，還有 AI Studio 和動態島藝術。更有在鎖定畫面上動起來的原況照片背景圖片。", [
  "4K 背景圖片庫，每天一張新的免費背景圖片。",
  "AI Studio：透過引導選項製作專屬背景圖片（Pro）。",
  "為你的背景圖片加上動態島裝飾。",
  "動態背景圖片現在以新格式儲存。App 會詢問你的背景圖片是否有動，沒動就提供另一個版本。",
  "全新 Pro 頁面、免費試用結束前的提醒，以及清楚的設定步驟。"]),
}

# One-tap icon themes (owner decision 2026-12-01): a What's New bullet after the Dynamic Island one, and the
# description's icon-pack line (the one starting with a bullet and naming 24 icons) rewritten to match.
ICONS = {
"en-US": ("One-tap icon themes: install a whole icon pack at once (Pro).",
  "• Icon packs: 4 coordinated sets of 24 icons, installed in one tap or set up with Shortcuts."),
"ar-SA": ("سمات أيقونات بنقرة واحدة: ثبّت حزمة أيقونات كاملة دفعة واحدة (Pro).",
  "• حزم الأيقونات: 4 مجموعات متناسقة من 24 أيقونة، تُثبَّت بنقرة واحدة أو باستخدام الاختصارات."),
"da": ("Symboltemaer med ét tryk: installer en hel symbolpakke på én gang (Pro).",
  "• Symbolpakker: 4 afstemte sæt med 24 symboler, der installeres med ét tryk eller via Genveje."),
"de-DE": ("Symbol-Themes mit einem Tippen: Installiere ein ganzes Symbolpaket auf einmal (Pro).",
  "• Symbolpakete: 4 aufeinander abgestimmte Sets mit je 24 Symbolen, mit einem Tippen installiert oder über Kurzbefehle eingerichtet."),
"es-ES": ("Temas de iconos con un toque: instala un pack de iconos completo de una vez (Pro).",
  "• Packs de iconos: 4 conjuntos coordinados de 24 iconos que se instalan con un toque o se configuran con Atajos."),
"fr-FR": ("Thèmes d’icônes en un geste : installe un pack d’icônes entier d’un coup (Pro).",
  "• Packs d’icônes : 4 ensembles coordonnés de 24 icônes, installés en un geste ou configurés avec Raccourcis."),
"hi": ("एक टैप में आइकन थीम: पूरा आइकन पैक एक साथ इंस्टॉल करें (Pro)।",
  "• आइकन पैक: 24 आइकन के 4 मेल खाते सेट, जिन्हें एक टैप में इंस्टॉल करें या शॉर्टकट्स से सेट करें।"),
"id": ("Tema ikon sekali ketuk: pasang satu paket ikon lengkap sekaligus (Pro).",
  "• Paket ikon: 4 set serasi berisi 24 ikon, dipasang dengan sekali ketuk atau diatur dengan Pintasan."),
"it": ("Temi di icone con un tocco: installa un intero pacchetto di icone in una volta (Pro).",
  "• Pacchetti di icone: 4 set coordinati da 24 icone, da installare con un tocco o impostare con Comandi Rapidi."),
"ja": ("ワンタップのアイコンテーマ：アイコンパックをまとめてインストール（Pro）。",
  "• アイコンパック：24個のアイコンからなる統一感のある4セット。ワンタップでインストール、またはショートカットで設定できます。"),
"ko": ("한 번에 설치하는 아이콘 테마: 아이콘 팩 전체를 한꺼번에 설치(Pro).",
  "• 아이콘 팩: 24개 아이콘으로 구성된 4가지 통일된 세트를 한 번에 설치하거나 단축어로 설정합니다."),
"nl-NL": ("Symboolthema’s met één tik: installeer een heel symboolpakket in één keer (Pro).",
  "• Symboolpakketten: 4 op elkaar afgestemde sets van 24 symbolen, met één tik geïnstalleerd of ingesteld met Opdrachten."),
"no": ("Symboltemaer med ett trykk: installer en hel symbolpakke på én gang (Pro).",
  "• Symbolpakker: 4 samkjørte sett med 24 symboler, som installeres med ett trykk eller settes opp med Snarveier."),
"pl": ("Motywy ikon jednym stuknięciem: zainstaluj cały pakiet ikon naraz (Pro).",
  "• Pakiety ikon: 4 spójne zestawy po 24 ikony, instalowane jednym stuknięciem lub ustawiane za pomocą Skrótów."),
"pt-BR": ("Temas de ícones com um toque: instale um pacote de ícones inteiro de uma vez (Pro).",
  "• Pacotes de ícones: 4 conjuntos coordenados de 24 ícones, instalados com um toque ou configurados com o app Atalhos."),
"ru": ("Темы значков в одно касание: установите весь набор значков сразу (Pro).",
  "• Наборы значков: 4 согласованных набора по 24 значка, которые устанавливаются в одно касание или через «Команды»."),
"sv": ("Symbolteman med ett tryck: installera ett helt symbolpaket på en gång (Pro).",
  "• Symbolpaket: 4 samordnade set med 24 symboler, som installeras med ett tryck eller ställs in via Genvägar."),
"th": ("ธีมไอคอนในแตะเดียว: ติดตั้งชุดไอคอนทั้งชุดได้ในครั้งเดียว (Pro)",
  "• ชุดไอคอน: 4 ชุดที่เข้ากัน ชุดละ 24 ไอคอน ติดตั้งได้ในแตะเดียวหรือตั้งค่าผ่านคำสั่งลัด"),
"tr": ("Tek dokunuşla simge temaları: bütün bir simge paketini tek seferde yükle (Pro).",
  "• Simge paketleri: 24 simgeden oluşan 4 uyumlu set, tek dokunuşla yüklenir ya da Kestirmeler ile ayarlanır."),
"vi": ("Chủ đề biểu tượng chỉ với một chạm: cài cả gói biểu tượng cùng lúc (Pro).",
  "• Gói biểu tượng: 4 bộ đồng bộ gồm 24 biểu tượng, cài đặt chỉ với một chạm hoặc thiết lập bằng Phím tắt."),
"zh-Hans": ("一键图标主题：一次安装整套图标（Pro）。",
  "• 图标包：4 套风格统一的图标，每套 24 个，可一键安装，也可通过“快捷指令”设置。"),
"zh-Hant": ("一鍵圖示主題：一次安裝整套圖示（Pro）。",
  "• 圖示包：4 套風格一致的圖示，每套 24 個，可一鍵安裝，也可透過「捷徑」設定。"),
}

files = {p.stem: p for p in target.glob("*.json")}
assert set(files) == set(T) == set(ICONS), set(files) ^ set(T) ^ set(ICONS)
for locale, (promo, bullets) in T.items():
    assert len(promo) <= 170, (locale, len(promo))
    assert len(bullets) == 5, locale
    fixes = json.loads((previous / f"{locale}.json").read_text())["whatsNew"].split("\n")[-1]
    data = json.loads(files[locale].read_text())
    icons_bullet, icons_line = ICONS[locale]
    bullets = bullets[:3] + [icons_bullet] + bullets[3:]
    data["whatsNew"] = "\n".join([f"• {b}" for b in bullets] + [fixes])
    lines = data["description"].split("\n")
    matches = [i for i, line in enumerate(lines) if line.startswith("•") and "24" in line]
    assert len(matches) == 1, (locale, "icon-pack line")
    lines[matches[0]] = icons_line
    data["description"] = "\n".join(lines)
    assert len(data["description"]) <= 4000, locale
    assert len(data["whatsNew"]) <= 4000, locale
    data["promotionalText"] = promo
    files[locale].write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
print("prepared", len(T), "locales in", target.relative_to(base.parent.parent))
