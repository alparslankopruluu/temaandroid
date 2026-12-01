#!/usr/bin/env python3
"""Rewrite What's New and the promotional text of metadata/version/1.0.5 for the expanded 1.0.5:
4K wallpaper library, AI Studio, Dynamic Island art and the new Live Photo format with its motion check.

    python3 scripts/m7d-metadata.py

Local preparation only; applying to App Store Connect is a separate approved `asc metadata apply`.
Only `whatsNew` and `promotionalText` change; description, keywords and URLs stay as they are. The closing
"fixes" line is reused from 1.0.4. The motion bullet says the format is built to move and that the app
checks; it does not claim the fix is confirmed. Idempotent.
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
  "Live wallpapers are now saved in a new format built to move on the Lock Screen. The app asks whether yours moved and repairs it if not.",
  "A new Pro page, a reminder before a free trial ends, and clear setup steps."]),
"ar-SA": ("جديد: مكتبة خلفيات 4K مع خلفية مجانية كل يوم، وAI Studio، وفن Dynamic Island. وخلفيات Live Photo تتحرك على شاشة القفل.", [
  "مكتبة خلفيات 4K مع خلفية جديدة مجانية كل يوم.",
  "AI Studio: اصنع خلفيتك من اختيارات موجّهة (Pro).",
  "زينة حول Dynamic Island لخلفياتك.",
  "تُحفظ الخلفيات الحية الآن بتنسيق جديد مصمم ليتحرك على شاشة القفل. يسألك التطبيق إن كانت خلفيتك قد تحركت ويصلحها إن لم تتحرك.",
  "صفحة Pro جديدة، وتذكير قبل انتهاء التجربة المجانية، وخطوات إعداد واضحة."]),
"da": ("Nyt: et 4K-baggrundsbibliotek med en gratis baggrund hver dag, AI Studio og Dynamic Island-kunst. Plus Live Photo-baggrunde, der bevæger sig på låseskærmen.", [
  "Et 4K-baggrundsbibliotek med en ny gratis baggrund hver dag.",
  "AI Studio: lav din egen baggrund ud fra guidede valg (Pro).",
  "Dynamic Island-pynt til dine baggrunde.",
  "Levende baggrunde gemmes nu i et nyt format, der er lavet til at bevæge sig på låseskærmen. Appen spørger, om din bevægede sig, og reparerer den, hvis ikke.",
  "En ny Pro-side, en påmindelse før en gratis prøveperiode slutter, og tydelige opsætningstrin."]),
"de-DE": ("Neu: eine 4K-Bibliothek mit einem Gratis-Hintergrund jeden Tag, AI Studio und Dynamic-Island-Kunst. Dazu Live Photos, die sich auf dem Sperrbildschirm bewegen.", [
  "Eine 4K-Hintergrundbibliothek mit jeden Tag einem neuen Gratis-Hintergrund.",
  "AI Studio: Gestalte deinen eigenen Hintergrund aus geführten Vorschlägen (Pro).",
  "Dynamic-Island-Accessoires für deine Hintergründe.",
  "Live-Hintergründe werden jetzt in einem neuen Format gesichert, das für Bewegung auf dem Sperrbildschirm gemacht ist. Die App fragt, ob sich deiner bewegt hat, und repariert ihn, falls nicht.",
  "Eine neue Pro-Seite, eine Erinnerung vor dem Ende einer Gratis-Testphase und klare Einrichtungsschritte."]),
"es-ES": ("Novedad: biblioteca de fondos 4K con un fondo gratis cada día, AI Studio y arte para la Dynamic Island. Y fondos Live Photo que se mueven en tu pantalla bloqueada.", [
  "Una biblioteca de fondos 4K con un fondo nuevo gratis cada día.",
  "AI Studio: crea tu propio fondo a partir de opciones guiadas (Pro).",
  "Accesorios para la Dynamic Island en tus fondos.",
  "Los fondos animados ahora se guardan en un formato nuevo pensado para moverse en la pantalla bloqueada. La app te pregunta si el tuyo se movió y lo repara si no.",
  "Una nueva página Pro, un recordatorio antes de que termine una prueba gratuita y pasos de configuración claros."]),
"fr-FR": ("Nouveau : une bibliothèque 4K avec un fond gratuit chaque jour, AI Studio et l’art Dynamic Island. Et des Live Photos qui bougent sur l’écran verrouillé.", [
  "Une bibliothèque de fonds d’écran 4K avec un nouveau fond gratuit chaque jour.",
  "AI Studio : crée ton propre fond d’écran à partir de choix guidés (Pro).",
  "Des accessoires Dynamic Island pour tes fonds d’écran.",
  "Les fonds animés sont maintenant enregistrés dans un nouveau format conçu pour bouger sur l’écran verrouillé. L’app te demande si le tien a bougé et le répare sinon.",
  "Une nouvelle page Pro, un rappel avant la fin d’un essai gratuit et des étapes de configuration claires."]),
"hi": ("नया: हर दिन एक मुफ़्त वॉलपेपर वाली 4K लाइब्रेरी, AI Studio और Dynamic Island आर्ट। साथ में Live Photo वॉलपेपर जो लॉक स्क्रीन पर चलते हैं।", [
  "4K वॉलपेपर लाइब्रेरी, जिसमें हर दिन एक नया मुफ़्त वॉलपेपर।",
  "AI Studio: दिए गए विकल्पों से अपना वॉलपेपर बनाएँ (Pro)।",
  "आपके वॉलपेपर के लिए Dynamic Island एक्सेसरी।",
  "लाइव वॉलपेपर अब एक नए फ़ॉर्मैट में सहेजे जाते हैं, जो लॉक स्क्रीन पर चलने के लिए बना है। ऐप पूछता है कि आपका वॉलपेपर चला या नहीं, और न चलने पर उसे ठीक करता है।",
  "नया Pro पेज, मुफ़्त ट्रायल खत्म होने से पहले रिमाइंडर, और साफ़ सेटअप चरण।"]),
"id": ("Baru: pustaka wallpaper 4K dengan wallpaper gratis setiap hari, AI Studio, dan seni Dynamic Island. Plus wallpaper Live Photo yang bergerak di Layar Kunci.", [
  "Pustaka wallpaper 4K dengan wallpaper gratis baru setiap hari.",
  "AI Studio: buat wallpaper Anda sendiri dari pilihan terpandu (Pro).",
  "Aksesori Dynamic Island untuk wallpaper Anda.",
  "Wallpaper hidup kini disimpan dalam format baru yang dibuat untuk bergerak di Layar Kunci. App menanyakan apakah wallpaper Anda bergerak dan memperbaikinya jika tidak.",
  "Halaman Pro baru, pengingat sebelum uji coba gratis berakhir, dan langkah penyiapan yang jelas."]),
"it": ("Novità: libreria di sfondi 4K con uno sfondo gratis ogni giorno, AI Studio e arte per la Dynamic Island. E sfondi Live Photo che si muovono sulla schermata di blocco.", [
  "Una libreria di sfondi 4K con un nuovo sfondo gratis ogni giorno.",
  "AI Studio: crea il tuo sfondo da scelte guidate (Pro).",
  "Accessori per la Dynamic Island sui tuoi sfondi.",
  "Gli sfondi animati ora vengono salvati in un nuovo formato pensato per muoversi sulla schermata di blocco. L’app ti chiede se il tuo si è mosso e lo ripara se no.",
  "Una nuova pagina Pro, un promemoria prima della fine di una prova gratuita e passaggi di configurazione chiari."]),
"ja": ("新機能：毎日1枚無料の壁紙がある4Kライブラリ、AI Studio、Dynamic Islandアート。ロック画面で動くLive Photos壁紙も。", [
  "毎日新しい無料壁紙が届く4K壁紙ライブラリ。",
  "AI Studio：ガイドに沿った選択から自分だけの壁紙を作成（Pro）。",
  "壁紙に添えるDynamic Islandアクセサリ。",
  "動く壁紙は、ロック画面で動くように作られた新しい形式で保存されるようになりました。動いたかどうかをアプリが確認し、動かなければ修復します。",
  "新しいProページ、無料トライアル終了前のリマインダー、わかりやすい設定手順。"]),
"ko": ("새 기능: 매일 무료 배경화면이 있는 4K 라이브러리, AI Studio, Dynamic Island 아트. 잠금 화면에서 움직이는 Live Photo 배경화면까지.", [
  "매일 새 무료 배경화면이 올라오는 4K 배경화면 라이브러리.",
  "AI Studio: 안내된 선택지로 나만의 배경화면 만들기(Pro).",
  "배경화면을 위한 Dynamic Island 액세서리.",
  "라이브 배경화면이 이제 잠금 화면에서 움직이도록 만든 새 형식으로 저장됩니다. 앱이 움직였는지 묻고, 움직이지 않으면 고쳐 줍니다.",
  "새로운 Pro 페이지, 무료 체험 종료 전 알림, 명확한 설정 단계."]),
"nl-NL": ("Nieuw: een 4K-bibliotheek met elke dag een gratis achtergrond, AI Studio en Dynamic Island-kunst. Plus Live Photo-achtergronden die bewegen op je toegangsscherm.", [
  "Een 4K-achtergrondbibliotheek met elke dag een nieuwe gratis achtergrond.",
  "AI Studio: maak je eigen achtergrond met begeleide keuzes (Pro).",
  "Dynamic Island-accessoires voor je achtergronden.",
  "Bewegende achtergronden worden nu bewaard in een nieuw formaat dat gemaakt is om te bewegen op het toegangsscherm. De app vraagt of de jouwe bewoog en repareert hem als dat niet zo is.",
  "Een nieuwe Pro-pagina, een herinnering voordat een gratis proefperiode eindigt en duidelijke instelstappen."]),
"no": ("Nytt: et 4K-bibliotek med en gratis bakgrunn hver dag, AI Studio og Dynamic Island-kunst. Pluss Live Photo-bakgrunner som beveger seg på låseskjermen.", [
  "Et 4K-bakgrunnsbibliotek med en ny gratis bakgrunn hver dag.",
  "AI Studio: lag din egen bakgrunn fra veiledede valg (Pro).",
  "Dynamic Island-pynt til bakgrunnene dine.",
  "Levende bakgrunner lagres nå i et nytt format laget for å bevege seg på låseskjermen. Appen spør om din beveget seg, og reparerer den hvis ikke.",
  "En ny Pro-side, en påminnelse før en gratis prøveperiode slutter, og tydelige oppsettstrinn."]),
"pl": ("Nowość: biblioteka tapet 4K z darmową tapetą każdego dnia, AI Studio i grafiki do Dynamic Island. Do tego tapety Live Photo, które ruszają się na ekranie blokady.", [
  "Biblioteka tapet 4K z nową darmową tapetą każdego dnia.",
  "AI Studio: stwórz własną tapetę z podpowiadanych opcji (Pro).",
  "Ozdoby wokół Dynamic Island do Twoich tapet.",
  "Żywe tapety zapisują się teraz w nowym formacie stworzonym do ruchu na ekranie blokady. Aplikacja pyta, czy Twoja tapeta się poruszyła, i naprawia ją, jeśli nie.",
  "Nowa strona Pro, przypomnienie przed końcem bezpłatnego okresu próbnego i jasne kroki konfiguracji."]),
"pt-BR": ("Novo: biblioteca de fundos 4K com um fundo grátis todo dia, AI Studio e arte para a Dynamic Island. E fundos Live Photo que se mexem na Tela Bloqueada.", [
  "Uma biblioteca de fundos 4K com um fundo novo grátis todo dia.",
  "AI Studio: crie seu próprio fundo a partir de escolhas guiadas (Pro).",
  "Acessórios da Dynamic Island para seus fundos.",
  "Fundos animados agora são salvos em um novo formato feito para se mexer na Tela Bloqueada. O app pergunta se o seu se mexeu e o corrige se não.",
  "Uma nova página Pro, um lembrete antes do fim de um teste gratuito e passos de configuração claros."]),
"ru": ("Новое: библиотека обоев 4K с бесплатными обоями каждый день, AI Studio и арт для Dynamic Island. А ещё обои Live Photo, которые двигаются на экране блокировки.", [
  "Библиотека обоев 4K: каждый день новые бесплатные обои.",
  "AI Studio: создайте свои обои по подсказанным вариантам (Pro).",
  "Украшения для Dynamic Island на ваших обоях.",
  "Живые обои теперь сохраняются в новом формате, созданном для движения на экране блокировки. Приложение спросит, двигаются ли ваши обои, и исправит их, если нет.",
  "Новая страница Pro, напоминание перед концом бесплатного пробного периода и понятные шаги настройки."]),
"sv": ("Nytt: ett 4K-bibliotek med en gratis bakgrund varje dag, AI Studio och Dynamic Island-konst. Plus Live Photo-bakgrunder som rör sig på låsskärmen.", [
  "Ett 4K-bakgrundsbibliotek med en ny gratis bakgrund varje dag.",
  "AI Studio: skapa din egen bakgrund utifrån guidade val (Pro).",
  "Dynamic Island-dekor till dina bakgrunder.",
  "Levande bakgrunder sparas nu i ett nytt format som är gjort för att röra sig på låsskärmen. Appen frågar om din rörde sig och reparerar den om inte.",
  "En ny Pro-sida, en påminnelse innan en gratis provperiod tar slut och tydliga inställningssteg."]),
"th": ("ใหม่: คลังภาพพื้นหลัง 4K พร้อมภาพฟรีทุกวัน, AI Studio และศิลปะ Dynamic Island รวมถึงภาพพื้นหลัง Live Photo ที่ขยับบนหน้าจอล็อค", [
  "คลังภาพพื้นหลัง 4K พร้อมภาพใหม่ฟรีทุกวัน",
  "AI Studio: สร้างภาพพื้นหลังของคุณเองจากตัวเลือกที่แนะนำ (Pro)",
  "ของตกแต่ง Dynamic Island สำหรับภาพพื้นหลังของคุณ",
  "ภาพพื้นหลังเคลื่อนไหวจะบันทึกในรูปแบบใหม่ที่สร้างมาเพื่อให้ขยับบนหน้าจอล็อค แอปจะถามว่าภาพของคุณขยับหรือไม่ และซ่อมให้ถ้าไม่ขยับ",
  "หน้า Pro ใหม่ การเตือนก่อนช่วงทดลองใช้ฟรีสิ้นสุด และขั้นตอนตั้งค่าที่ชัดเจน"]),
"tr": ("Yeni: her gün ücretsiz bir duvar kâğıdı sunan 4K kütüphane, AI Studio ve Dynamic Island sanatı. Üstelik Kilitli Ekran’da hareket eden Live Photo duvar kâğıtları.", [
  "Her gün yeni bir ücretsiz duvar kâğıdı sunan 4K duvar kâğıdı kütüphanesi.",
  "AI Studio: rehberli seçimlerle kendi duvar kâğıdını oluştur (Pro).",
  "Duvar kâğıtların için Dynamic Island süsleri.",
  "Hareketli duvar kâğıtları artık Kilitli Ekran’da hareket etmek için tasarlanmış yeni bir biçimde kaydediliyor. Uygulama seninkinin hareket edip etmediğini sorar, etmediyse onarır.",
  "Yeni bir Pro sayfası, ücretsiz deneme bitmeden hatırlatma ve net kurulum adımları."]),
"vi": ("Mới: thư viện hình nền 4K với một hình nền miễn phí mỗi ngày, AI Studio và nghệ thuật Dynamic Island. Cùng hình nền Live Photo chuyển động trên Màn hình khóa.", [
  "Thư viện hình nền 4K với một hình nền mới miễn phí mỗi ngày.",
  "AI Studio: tự tạo hình nền từ các lựa chọn có hướng dẫn (Pro).",
  "Phụ kiện Dynamic Island cho hình nền của bạn.",
  "Hình nền động giờ được lưu ở định dạng mới, được tạo để chuyển động trên Màn hình khóa. Ứng dụng sẽ hỏi hình nền của bạn có chuyển động không và sửa lại nếu không.",
  "Trang Pro mới, lời nhắc trước khi dùng thử miễn phí kết thúc và các bước cài đặt rõ ràng."]),
"zh-Hans": ("新功能：4K 墙纸库每天一张免费墙纸，还有 AI Studio 和灵动岛艺术。更有在锁定屏幕上动起来的实况照片墙纸。", [
  "4K 墙纸库，每天一张新的免费墙纸。",
  "AI Studio：通过引导选项制作专属墙纸（Pro）。",
  "为你的墙纸添加灵动岛装饰。",
  "动态墙纸现在以新格式保存，专为在锁定屏幕上动起来而设计。App 会询问你的墙纸是否动了，没动就帮你修复。",
  "全新 Pro 页面、免费试用结束前的提醒，以及清晰的设置步骤。"]),
"zh-Hant": ("新功能：4K 背景圖片庫每天一張免費背景圖片，還有 AI Studio 和動態島藝術。更有在鎖定畫面上動起來的原況照片背景圖片。", [
  "4K 背景圖片庫，每天一張新的免費背景圖片。",
  "AI Studio：透過引導選項製作專屬背景圖片（Pro）。",
  "為你的背景圖片加上動態島裝飾。",
  "動態背景圖片現在以新格式儲存，專為在鎖定畫面上動起來而設計。App 會詢問你的背景圖片是否有動，沒動就幫你修復。",
  "全新 Pro 頁面、免費試用結束前的提醒，以及清楚的設定步驟。"]),
}

files = {p.stem: p for p in target.glob("*.json")}
assert set(files) == set(T), set(files) ^ set(T)
for locale, (promo, bullets) in T.items():
    assert len(promo) <= 170, (locale, len(promo))
    assert len(bullets) == 5, locale
    fixes = json.loads((previous / f"{locale}.json").read_text())["whatsNew"].split("\n")[-1]
    data = json.loads(files[locale].read_text())
    data["whatsNew"] = "\n".join([f"• {b}" for b in bullets] + [fixes])
    assert len(data["whatsNew"]) <= 4000, locale
    data["promotionalText"] = promo
    files[locale].write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
print("prepared", len(T), "locales in", target.relative_to(base.parent.parent))
