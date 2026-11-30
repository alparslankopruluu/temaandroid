#!/usr/bin/env python3
"""Add or update the 1.0.5 paywall price line and trial reminder strings in every locale.

    python3 scripts/add-m7b-strings.py && python3 scripts/build-localizations.py

The reminder names the iOS Settings app and its Subscriptions page with Apple's own terms per language.
"""
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
LOCALES = ["en", "ar", "da", "de", "es", "fr", "hi", "id", "it", "ja", "ko", "nb", "nl", "pl", "pt-BR", "ru", "sv", "th", "tr", "vi", "zh-Hans", "zh-Hant"]

S = {
"pro.trial.switch": {
 "en": "Prefer to try first? %d days free with Yearly", "ar": "تفضّل التجربة أولًا؟ %d أيام مجانًا مع الخطة السنوية", "da": "Vil du hellere prøve først? %d dage gratis med Årligt",
 "de": "Lieber erst testen? %d Tage gratis mit Jährlich", "es": "¿Prefieres probar primero? %d días gratis con Anual", "fr": "Envie d’essayer d’abord ? %d jours offerts avec Annuel",
 "hi": "पहले आज़माना चाहते हैं? वार्षिक के साथ %d दिन मुफ़्त", "id": "Ingin coba dulu? Gratis %d hari dengan Tahunan", "it": "Preferisci provare prima? %d giorni gratis con Annuale",
 "ja": "まず試したい方は、年額プランで%d日間無料", "ko": "먼저 써 보고 싶다면? 연간 플랜으로 %d일 무료", "nb": "Vil du heller prøve først? %d dager gratis med Årlig",
 "nl": "Liever eerst proberen? %d dagen gratis met Jaarlijks", "pl": "Wolisz najpierw wypróbować? %d dni za darmo w planie Rocznie", "pt-BR": "Prefere testar antes? %d dias grátis com o Anual",
 "ru": "Хотите сначала попробовать? %d дн. бесплатно с планом «На год»", "sv": "Vill du hellre testa först? %d dagar gratis med Årsvis", "th": "อยากลองก่อนไหม ฟรี %d วันกับแผนรายปี",
 "tr": "Önce denemek mi istersin? Yıllık ile %d gün ücretsiz", "vi": "Muốn dùng thử trước? Miễn phí %d ngày với gói Hàng năm", "zh-Hans": "想先试用？选择按年方案可免费 %d 天", "zh-Hant": "想先試用？選擇每年方案可免費 %d 天"},
# Lifetime card badge; owner-provided table shared with another worker, keep verbatim.
"pro.bestValue": {
 "en": "Best value", "ar": "أفضل قيمة", "da": "Bedste værdi", "de": "Bestes Angebot", "es": "Mejor valor", "fr": "Meilleure offre", "hi": "सबसे किफ़ायती", "id": "Paling hemat", "it": "Più conveniente", "ja": "いちばんお得", "ko": "가성비 최고", "nb": "Best verdi", "nl": "Beste koop", "pl": "Najkorzystniej", "pt-BR": "Melhor custo-benefício", "ru": "Самое выгодное", "sv": "Mest prisvärd", "th": "คุ้มที่สุด", "tr": "En avantajlı", "vi": "Tiết kiệm nhất", "zh-Hans": "最划算", "zh-Hant": "最划算"},
"pro.price.lifetimeNote": {
 "en": "%@ once. No subscription.", "ar": "%@ مرة واحدة. بلا اشتراك.", "da": "%@ én gang. Intet abonnement.",
 "de": "Einmalig %@. Kein Abo.", "es": "%@ un solo pago. Sin suscripción.", "fr": "%@ une seule fois. Sans abonnement.",
 "hi": "%@ एक बार। कोई सब्सक्रिप्शन नहीं।", "id": "%@ sekali bayar. Tanpa langganan.", "it": "%@ una tantum. Nessun abbonamento.",
 "ja": "%@（1回のみ）。サブスクリプションなし。", "ko": "%@ 1회 결제. 구독 없음.", "nb": "%@ én gang. Ingen abonnement.",
 "nl": "Eenmalig %@. Geen abonnement.", "pl": "%@ jednorazowo. Bez subskrypcji.", "pt-BR": "%@ uma única vez. Sem assinatura.",
 "ru": "%@ один раз. Без подписки.", "sv": "%@ en gång. Inget abonnemang.", "th": "%@ ครั้งเดียว ไม่ต้องสมัครสมาชิก",
 "tr": "Tek seferlik %@. Abonelik yok.", "vi": "%@ một lần. Không đăng ký.", "zh-Hans": "一次性 %@，无需订阅。", "zh-Hant": "一次性 %@，無需訂閱。"},
"pro.timeline.reminder": {
 "en": "The day before it ends", "ar": "قبل انتهائها بيوم", "da": "Dagen før den slutter",
 "de": "Einen Tag vor dem Ende", "es": "El día antes de que termine", "fr": "La veille de la fin",
 "hi": "खत्म होने से एक दिन पहले", "id": "Sehari sebelum berakhir", "it": "Il giorno prima della fine",
 "ja": "終了の前日", "ko": "끝나기 하루 전", "nb": "Dagen før den slutter",
 "nl": "De dag voordat hij eindigt", "pl": "Dzień przed końcem", "pt-BR": "Um dia antes de terminar",
 "ru": "За день до окончания", "sv": "Dagen innan den tar slut", "th": "หนึ่งวันก่อนสิ้นสุด",
 "tr": "Bitmeden bir gün önce", "vi": "Một ngày trước khi kết thúc", "zh-Hans": "结束前一天", "zh-Hant": "結束前一天"},
"pro.timeline.reminderDetail": {
 "en": "You get a notification that your trial ends tomorrow.", "ar": "يصلك إشعار بأن التجربة تنتهي غدًا.", "da": "Du får en notifikation om, at prøveperioden slutter i morgen.",
 "de": "Du bekommst eine Mitteilung, dass deine Testphase morgen endet.", "es": "Recibes una notificación de que la prueba termina mañana.", "fr": "Tu reçois une notification : ton essai se termine demain.",
 "hi": "आपको सूचना मिलेगी कि ट्रायल कल खत्म होगा।", "id": "Anda menerima notifikasi bahwa uji coba berakhir besok.", "it": "Ricevi una notifica che la prova termina domani.",
 "ja": "トライアルが明日終わることを通知でお知らせします。", "ko": "체험이 내일 끝난다는 알림을 받습니다.", "nb": "Du får et varsel om at prøveperioden slutter i morgen.",
 "nl": "Je krijgt een melding dat je proefperiode morgen eindigt.", "pl": "Dostaniesz powiadomienie, że okres próbny kończy się jutro.", "pt-BR": "Você recebe uma notificação de que o teste termina amanhã.",
 "ru": "Придёт уведомление, что пробный период заканчивается завтра.", "sv": "Du får en notis om att provperioden tar slut i morgon.", "th": "คุณจะได้รับการแจ้งเตือนว่าช่วงทดลองใช้จะหมดพรุ่งนี้",
 "tr": "Denemenin yarın biteceğini bildiren bir bildirim alırsın.", "vi": "Bạn sẽ nhận thông báo rằng thời gian dùng thử kết thúc vào ngày mai.", "zh-Hans": "你会收到试用明天结束的通知。", "zh-Hant": "你會收到試用明天結束的通知。"},
"trial.reminder.title": {
 "en": "Your ScreenMotion trial ends tomorrow", "ar": "تنتهي تجربة ScreenMotion غدًا", "da": "Din prøveperiode med ScreenMotion slutter i morgen",
 "de": "Deine ScreenMotion-Testphase endet morgen", "es": "Tu prueba de ScreenMotion termina mañana", "fr": "Ton essai ScreenMotion se termine demain",
 "hi": "आपका ScreenMotion ट्रायल कल खत्म होगा", "id": "Uji coba ScreenMotion Anda berakhir besok", "it": "La tua prova di ScreenMotion termina domani",
 "ja": "ScreenMotionのトライアルは明日終了します", "ko": "ScreenMotion 체험이 내일 끝납니다", "nb": "Prøveperioden din for ScreenMotion slutter i morgen",
 "nl": "Je ScreenMotion-proefperiode eindigt morgen", "pl": "Okres próbny ScreenMotion kończy się jutro", "pt-BR": "Seu teste do ScreenMotion termina amanhã",
 "ru": "Пробный период ScreenMotion заканчивается завтра", "sv": "Din provperiod för ScreenMotion tar slut i morgon", "th": "ช่วงทดลองใช้ ScreenMotion จะหมดพรุ่งนี้",
 "tr": "ScreenMotion denemen yarın bitiyor", "vi": "Thời gian dùng thử ScreenMotion kết thúc vào ngày mai", "zh-Hans": "你的 ScreenMotion 试用明天结束", "zh-Hant": "你的 ScreenMotion 試用明天結束"},
"trial.reminder.body": {
 "en": "To manage it, open Settings, tap your name, then Subscriptions.", "ar": "لإدارتها، افتح «الإعدادات» واضغط على اسمك ثم «الاشتراكات».", "da": "Du kan administrere den i Indstillinger: tryk på dit navn og derefter Abonnementer.",
 "de": "Verwalten kannst du sie in „Einstellungen“: Tippe auf deinen Namen und dann auf „Abonnements“.", "es": "Para gestionarla, abre Ajustes, toca tu nombre y luego Suscripciones.", "fr": "Pour la gérer, ouvre Réglages, touche ton nom, puis Abonnements.",
 "hi": "इसे प्रबंधित करने के लिए सेटिंग्ज़ खोलें, अपने नाम पर टैप करें, फिर सब्सक्रिप्शन चुनें।", "id": "Untuk mengelolanya, buka Pengaturan, ketuk nama Anda, lalu Langganan.", "it": "Per gestirla, apri Impostazioni, tocca il tuo nome e poi Abbonamenti.",
 "ja": "管理するには「設定」を開き、自分の名前をタップしてから「サブスクリプション」を選びます。", "ko": "관리하려면 설정을 열고 이름을 탭한 다음 구독을 선택하세요.", "nb": "Du kan administrere den i Innstillinger: trykk på navnet ditt og deretter Abonnementer.",
 "nl": "Beheer het via Instellingen: tik op je naam en dan op Abonnementen.", "pl": "Aby nim zarządzać, otwórz Ustawienia, stuknij swoje imię i nazwisko, a potem Subskrypcje.", "pt-BR": "Para gerenciar, abra Ajustes, toque no seu nome e depois em Assinaturas.",
 "ru": "Чтобы управлять им, откройте «Настройки», коснитесь своего имени и выберите «Подписки».", "sv": "Hantera den i Inställningar: tryck på ditt namn och sedan på Prenumerationer.", "th": "หากต้องการจัดการ ให้เปิด การตั้งค่า แตะชื่อของคุณ แล้วแตะ การสมัครรับ",
 "tr": "Yönetmek için Ayarlar’ı aç, adına ve ardından Abonelikler’e dokun.", "vi": "Để quản lý, hãy mở Cài đặt, chạm vào tên của bạn, rồi chọn Gói đăng ký.", "zh-Hans": "如需管理，请打开“设置”，轻点你的姓名，然后轻点“订阅”。", "zh-Hant": "如需管理，請打開「設定」，點一下你的名稱，然後點一下「訂閱」。"},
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
