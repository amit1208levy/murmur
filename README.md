# Murmur — Claude בקיצור דרך, ב-Dynamic Island

לוחצים על כפתור הפעולה (או טפטוף על גב הטלפון), כותבים או "מדברים בשפתיים",
Claude חושב ב-Dynamic Island, התשובה קופצת לכמה שניות ונעלמת. בלי לפתוח אפליקציה.

## מה יש בפנים

| חלק | מה הוא עושה |
|---|---|
| **Show Claude Thinking / Show Claude Answer** | מחברים את אפליקציית Claude הרשמית ל-Dynamic Island (על המנוי שלך) |
| **Ask Claude** (פעולת קיצור, עם מפתח API) | שולח טקסט ל-Claude ברקע, מציג "חושב…" ואז את התשובה ב-Dynamic Island, ומחזיר את התשובה לקיצור (להקראה, העתקה…) |
| **Do with Claude** | Claude הופך בקשה לפעולה אחת: שיחה, הודעה, מייל, מפות, אתר, או קיצור מהרשימה שאישרת. מבצע מיד (אפשר להפעיל שאלת אישור בהגדרות) |
| **Type to Claude** | פותח את Murmur עם המקלדת מוכנה (גם כפתור במרכז הבקרה) |
| `murmur://ask?text=…` | כל אפליקציה שיודעת לפתוח קישור יכולה לשלוח טקסט ל-Claude |
| הגדרות | מפתח API (ב-Keychain בלבד), בחירת מודל, כמה שניות התשובה נשארת, המשך שיחה, רשימת קיצורים מותרים |

## Claude על ה-Mac שלך (מומלץ)

לוחצים על כפתור הפעולה ומדברים. Murmur מקשיב (ב-Dynamic Island), שולח ל-Claude Code
שרץ על ה-Mac שלך עם המנוי, והתשובה קופצת ב-Dynamic Island. **שיחה אחת רציפה**, ו-Claude
יכול לעשות הכול ב-Mac: יומן, קבצים, אינטרנט, החיבורים של החשבון.

**הגדרה, פעם אחת:**

1. ב-Mac, התקן את Claude Code והתחבר (מקלידים `claude` ואז `/login`):
   ```bash
   curl -fsSL https://claude.ai/install.sh | bash
   ```
2. התקן [Tailscale](https://tailscale.com/download) ב-Mac ובאייפון, באותו חשבון.
3. ב-Mac, ב-Terminal:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/amit1208levy/murmur/main/mac/install.sh | bash
   ```
4. באייפון: Murmur ← ⚙︎ ← "ה-Mac שלי" ← **הדבק חיבור מה-Mac**, ואשר מיקרופון.
5. הגדרות ← כפתור הפעולה ← קיצור ← Murmur ← **Talk to Claude**.

**אבטחה:** השרת ב-Mac מאזין רק ל-127.0.0.1, ו-Tailscale חושף אותו ב-HTTPS רק למכשירים שלך.
כל בקשה צריכה סיסמה סודית (קובץ שרק אתה קורא ב-Mac, Keychain בטלפון), ורק מטלפון פתוח.
Claude מקבל גישה מלאה, חוץ מרשימה קצרה של פקודות הרסניות (`sudo`, `rm -r`, `diskutil`,
`security`…). זו הגנה מטעויות, לא ממי שמחזיק את הסיסמה. מה Claude עשה נרשם ב-
`~/Library/Application Support/MurmurBridge/actions.log`, בלי תוכן השיחה.
הסרה: `bash install.sh --uninstall`.

## התקנה דרך TestFlight (בלי Mac)

כל דחיפה ל-`main` נבנית, נחתמת ועולה ל-TestFlight אוטומטית. הגדרה חד-פעמית:

**1. מזהה לאפליקציה** — [developer.apple.com](https://developer.apple.com/account/resources/identifiers/list) ←
Identifiers ← ➕ ← App IDs ← App ← Explicit, Bundle ID:
`io.github.amit1208levy.murmur`

**2. האפליקציה ב-App Store Connect** — [appstoreconnect.apple.com](https://appstoreconnect.apple.com/apps) ← ➕ ← New App:
iOS, שם כלשהו פנוי (למשל "Murmur AL"), Bundle ID מהשלב הקודם, SKU `murmur`.

**3. מפתח API** — App Store Connect ← Users and Access ← Integrations ← App Store Connect API ←
Team Keys ← ➕, תפקיד **Admin** (צריך אותו לחתימה בענן). הורד את קובץ ה-`.p8` (אפשר רק פעם אחת).

**4. שני Secrets בריפו** — GitHub ← murmur ← Settings ← Secrets and variables ← Actions ← New repository secret:

| שם | מה לשים |
|---|---|
| `ASC_KEY_ID` | ה-Key ID של המפתח |
| `ASC_PRIVATE_KEY` | כל התוכן של קובץ ה-`.p8`, כולל שורות ה-BEGIN/END |

**5. הרצה** — GitHub ← Actions ← TestFlight ← Run workflow. אחרי ~15 דקות עיבוד של Apple:
App Store Connect ← האפליקציה ← TestFlight ← Internal Testing ← הוסף את עצמך,
ובאייפון התקן את אפליקציית **TestFlight** ומשם את Murmur.

**6.** באפליקציה: ⚙︎ ← הדבק מפתח Claude API מ-platform.claude.com ← שמור.

המפתחות נשמרים רק כ-Secrets מוצפנים של GitHub, הקובץ נמחק מהשרת בסוף כל ריצה, ושום דבר מהם לא מודפס ללוג.

## התקנה דרך Xcode (אם יש Mac)

```bash
brew install xcodegen
```

```bash
cd murmur && xcodegen && open Murmur.xcodeproj
```

בחר Team ב-Signing לשני ה-targets, חבר את האייפון ולחץ Run.

## הקיצור שקופץ ונעלם: Claude דרך האפליקציה הרשמית (ברירת המחדל)

Claude עונה דרך האפליקציה הרשמית של Claude, על המנוי שלך ב-claude.ai, בלי מפתח API.
Murmur מציג את "חושב…" ואת התשובה ב-Dynamic Island ושומר היסטוריה.
דרוש: אפליקציית Claude מותקנת ומחוברת, iOS 18 ומעלה.

באפליקציית **קיצורים** צור קיצור חדש בשם `Murmur`:

1. ⓘ ← **הצג בגיליון שיתוף**. בראש הקיצור, ליד "אם אין קלט", בחר **בקש** ← **טקסט**.
   כך הקיצור מקבל טקסט מ-Murmur או מאפליקציה אחרת, ואם אין, שואל אותך (עם כל מקלדת).
2. **Show Claude Thinking** (Murmur) ← Question = *קלט קיצור*
3. **Ask Claude** (Claude) ← ההודעה = *קלט קיצור*
4. **Show Claude Answer** (Murmur) ← Answer = *התשובה של Ask Claude*, Question = *קלט קיצור*
5. (לא חובה) **הקרא טקסט** ← התשובה

ואז:
- **כפתור הפעולה**: הגדרות ← כפתור הפעולה ← קיצור ← `Murmur`
- **הקשה בגב**: הגדרות ← נגישות ← מגע ← הקשה בגב ← הקשה כפולה ← `Murmur`
- **מתוך Murmur**: כפתור "שלח" מעביר את הטקסט לאותו קיצור.

ההוראות מופיעות גם במסך הראשי של Murmur. אפשר לעבור למפתח API בהגדרות.

## חיבור ל-Silent Speak (כתיבה בתנועות שפתיים)

לא מצאתי ב-App Store אפליקציה בשם Silent Speak, אז Murmur מקבל טקסט מכל מקור.
בדוק מה Silent Speak יודע לעשות ובחר את הדרך שמתאימה:

| אם Silent Speak… | אז |
|---|---|
| הוא **מקלדת** | בקיצור למעלה, בחלון של Ask for Input לחץ על 🌐 ועבור למקלדת שלו. אותו דבר בתוך Murmur |
| מציע **פעולה באפליקציית קיצורים** | שים את הפעולה שלו במקום Ask for Input, והעבר את הטקסט ל-Ask Claude |
| **מעתיק** את הטקסט | במקום Ask for Input שים **Get Clipboard** |
| יודע **לפתוח קישור** או לשתף | `murmur://ask?text=` ואחריו הטקסט |

Claude מקבל הוראה שהטקסט עלול להגיע מקריאת שפתיים עם טעויות, ולנחש למה התכוונת.

## שליטה בטלפון דרך Claude (על המנוי)

iOS לא מאפשר לאפליקציה לשלוט באפליקציות אחרות (אין API נגישות כמו באנדרואיד).
מה ש-Murmur כן עושה: Claude בוחר פעולה אחת, ו-Murmur מבצע אותה מיד (שאלת אישור אפשר להפעיל בהגדרות):
שיחה או הודעה (גם לפי שם איש קשר), מייל, מפות, אתר, או קיצור מהרשימה שאישרת בהגדרות.
כל דבר שקיצור יודע לעשות (פנס, מצב שינה, בית חכם, מוזיקה) Claude יכול להפעיל דרכו.

קיצור בשם `Murmur Do` (עם "הצג בגיליון שיתוף" ו"אם אין קלט: בקש טקסט"):

1. **Get Claude Command Prompt** (Murmur) ← Request = *קלט קיצור*
2. **Show Claude Thinking** (Murmur) ← Question = *קלט קיצור*
3. **Ask Claude** (Claude) ← ההודעה = *התוצאה של Get Claude Command Prompt*
4. **Run Claude Command** (Murmur) ← Claude's response = *התשובה של Ask Claude*

Claude רק מציע. Murmur מקבל רק את הפעולות שברשימה, בונה כל קישור בעצמו,
מפעיל קיצור רק אם הוא ברשימה שלך, ושואל אותך לפני כל פעולה.
הודעה נפתחת מוכנה ב-Messages, ואת השליחה אתה לוחץ.

לשליטה מלאה בממשק יש את **שליטה קולית** של iOS (הגדרות ← נגישות ← שליטה קולית).

## אבטחה

- המפתח נשמר רק ב-Keychain של המכשיר (לא מסתנכרן ל-iCloud, לא בגיבוי, לא בקוד, לא בלוג).
- כל טקסט נבדק (ריק, ארוך מ-4,000 תווים, תווי בקרה) לפני שהוא נשלח.
- Claude לא מקבל כתובת גולמית: הקישורים נבנים בקוד מרשימה סגורה (tel, sms, mailto, maps, https),
  וקיצור רץ רק אם הוא ברשימה שלך. iOS שואל לפני שיחה, והודעה או מייל נפתחים כטיוטה.
- הודעות שגיאה כלליות, בלי פרטי שרת.
- אנשי קשר: רק אם אישרת, רק שמות ומספרים, רק לשיחה או הודעה שביקשת, ולא נשלחים לשום מקום.
- ההיסטוריה (50 אחרונות) נשמרת רק במכשיר, עם הצפנת קבצים של iOS. אפשר למחוק במסך הראשי.

## מודל

ברירת המחדל היא Claude Opus 5.5 עם effort נמוך, כדי שהתשובות יהיו מהירות.
אפשר לעבור ל-Sonnet 5.5 או Haiku 5.5 בהגדרות. אם בדיקת בטיחות דוחה בקשה,
ה-API מנסה אוטומטית מודל מתאים אחר (`fallbacks: "default"`).
