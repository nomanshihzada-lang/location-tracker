require "import"
import "android.content.Context"
import "android.content.Intent"
import "android.net.Uri"
import "android.location.LocationManager"
import "android.location.Geocoder"
import "java.util.Locale"
import "android.app.AlertDialog"
import "android.view.WindowManager"
import "android.content.ClipData"
import "android.widget.LinearLayout"
import "android.widget.TextView"
import "android.widget.ScrollView"
import "android.widget.Button"
import "android.graphics.Color"
import "android.os.Handler"
import "android.os.Looper"
import "android.os.Build"
import "java.net.URLEncoder"
import "org.json.JSONObject"

-- Global State (Default English, Version 1.1)
local currentLat = nil
local currentLon = nil
local currentAccuracy = 0
local selectedLangCode = "en"
local selectedCountryCode = "US"
local mainDialog = nil
local isClosingEntireApp = false
local latestFullCopyText = ""

local APP_HEADER = "Location Tracker Version 1.1 - Developed by All Technology Update 🇵🇰"

-- Create Dark Theme AlertDialog Builder (Prevents White-on-White visibility bug)
local function createDarkBuilder()
    local ok, builder = pcall(function()
        return AlertDialog.Builder(service, AlertDialog.THEME_DEVICE_DEFAULT_DARK)
    end)
    if ok and builder then
        return builder
    end
    return AlertDialog.Builder(service)
end

-- Calculate distance in meters between two GPS coordinates
local function calculateDistanceMeters(lat1, lon1, lat2, lon2)
    local rad = math.pi / 180
    local dLat = (lat2 - lat1) * rad
    local dLon = (lon2 - lon1) * rad
    local a = math.sin(dLat / 2) * math.sin(dLat / 2) +
              math.cos(lat1 * rad) * math.cos(lat2 * rad) *
              math.sin(dLon / 2) * math.sin(dLon / 2)
    local c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
    return math.floor(6371000 * c)
end

-- Filter out meaningless map codes like "W456" or pure numbers
local function isValidPlaceName(name)
    if not name then return false end
    local trimmed = string.gsub(tostring(name), "^%s*(.-)%s*$", "%1")
    if #trimmed < 3 then return false end
    if string.match(trimmed, "^%d+$") then return false end
    if string.match(trimmed, "^[A-Za-z]%d+$") then return false end
    if string.match(trimmed, "^[A-Za-z][A-Za-z]?%d+$") then return false end
    return true
end

-- Convert raw map tags into clear human-readable category names
local function formatCategoryName(rawTag)
    if not rawTag or rawTag == "" then return "Famous Place" end
    local tag = string.lower(tostring(rawTag))
    local map = {
        place_of_worship = "Mosque / Worship Place",
        mosque = "Mosque",
        hospital = "Hospital",
        clinic = "Clinic / Medical Center",
        pharmacy = "Medical Store / Pharmacy",
        doctors = "Doctor / Clinic",
        school = "School",
        college = "College",
        university = "University",
        bank = "Bank",
        atm = "ATM",
        fuel = "Petrol Pump",
        marketplace = "Market / Bazaar",
        supermarket = "Supermarket / Mart",
        mall = "Shopping Mall / Plaza",
        convenience = "General Store",
        bakery = "Bakery",
        restaurant = "Restaurant / Hotel",
        cafe = "Cafe",
        bus_station = "Bus Stop / Terminal",
        bus_stop = "Bus Stop",
        police = "Police Station",
        post_office = "Post Office",
        park = "Park",
        stadium = "Stadium / Ground",
        townhall = "Community / Govt Office",
        courthouse = "Court"
    }
    if map[tag] then
        return map[tag]
    end
    local clean = string.gsub(tag, "_", " ")
    return string.upper(string.sub(clean, 1, 1)) .. string.sub(clean, 2)
end

-- Complete Languages List (English Default first)
local languagesList = {
    {name = "English (Default)", code = "en", country = "US"},
    {name = "اردو (Urdu)", code = "ur", country = "PK"},
    {name = "العربية (Arabic)", code = "ar", country = "SA"},
    {name = "हिन्दी (Hindi)", code = "hi", country = "IN"},
    {name = "پنجابی / ਪੰਜਾਬੀ (Punjabi)", code = "pa", country = "PK"},
    {name = "پښتو (Pashto)", code = "ps", country = "AF"},
    {name = "سنڌي (Sindhi)", code = "sd", country = "PK"},
    {name = "فارسی (Persian)", code = "fa", country = "IR"},
    {name = "বাংলা (Bengali)", code = "bn", country = "BD"},
    {name = "Türkçe (Turkish)", code = "tr", country = "TR"},
    {name = "Español (Spanish)", code = "es", country = "ES"},
    {name = "Français (French)", code = "fr", country = "FR"},
    {name = "Deutsch (German)", code = "de", country = "DE"},
    {name = "Русский (Russian)", code = "ru", country = "RU"},
    {name = "中文 (Chinese Simplified)", code = "zh", country = "CN"},
    {name = "日本語 (Japanese)", code = "ja", country = "JP"},
    {name = "한국어 (Korean)", code = "ko", country = "KR"},
    {name = "Português (Portuguese)", code = "pt", country = "BR"},
    {name = "Italiano (Italian)", code = "it", country = "IT"},
    {name = "Nederlands (Dutch)", code = "nl", country = "NL"},
    {name = "Bahasa Indonesia (Indonesian)", code = "id", country = "ID"},
    {name = "Bahasa Melayu (Malay)", code = "ms", country = "MY"},
    {name = "தமிழ் (Tamil)", code = "ta", country = "IN"},
    {name = "తెలుగు (Telugu)", code = "te", country = "IN"},
    {name = "मराठी (Marathi)", code = "mr", country = "IN"},
    {name = "ગુજરાતી (Gujarati)", code = "gu", country = "IN"},
    {name = "Kiswahili (Swahili)", code = "sw", country = "KE"},
    {name = "ไทย (Thai)", code = "th", country = "TH"},
    {name = "Tiếng Việt (Vietnamese)", code = "vi", country = "VN"},
    {name = "Polski (Polish)", code = "pl", country = "PL"},
    {name = "Українська (Ukrainian)", code = "uk", country = "UA"},
    {name = "Ελληνικά (Greek)", code = "el", country = "GR"},
    {name = "Svenska (Swedish)", code = "sv", country = "SE"},
    {name = "Română (Romanian)", code = "ro", country = "RO"},
    {name = "Čeština (Czech)", code = "cs", country = "CZ"},
    {name = "Magyar (Hungarian)", code = "hu", country = "HU"},
    {name = "עברית (Hebrew)", code = "he", country = "IL"},
    {name = "Filipino (Tagalog)", code = "fil", country = "PH"},
    {name = "नेपाली (Nepali)", code = "ne", country = "NP"},
    {name = "සිංහල (Sinhala)", code = "si", country = "LK"}
}

-- UI Labels based on selected language
local function getLabels(lang)
    if lang == "ur" then
        return {
            dialogTitle = "لوکیشن ٹریکر",
            famousHeader = "آپ کے آس پاس مشہور مقامات (پارسل / ڈلیوری پوائنٹس):",
            searchingFamous = "آس پاس کے مشہور مقامات تلاش کیے جا رہے ہیں...",
            noFamousFound = "اس علاقے میں قریبی مشہور مقامات کا ڈیٹا دستیاب نہیں ہے",
            away = "میٹر دور",
            fullAddr = "مکمل پتہ",
            house = "گھر / عمارت نمبر",
            street = "گلی / سڑک",
            area = "محلہ / علاقہ",
            city = "شہر",
            district = "ضلع",
            province = "صوبہ",
            postal = "پوسٹل کوڈ",
            country = "ملک",
            acc = "درستگی (Accuracy)",
            meters = "میٹر",
            waShareBtn = "Direct WhatsApp Share (واٹس ایپ شیئر)",
            copyAll = "مکمل پتہ کاپی کریں",
            copied = "کاپی ہو گیا: ",
            copiedAll = "مکمل لوکیشن کلپ بورڈ پر کاپی ہو گئی ہے۔",
            langBtn = "Languages (زبانیں)",
            feedbackBtn = "Feedback & Support",
            socialBtn = "Social Support",
            aboutBtn = "About",
            exitBtn = "Exit",
            closed = "بند کر دیا گیا۔",
            noAddr = "ایڈریس کی تفصیلات اس زبان میں دستیاب نہیں ہو سکیں۔"
        }
    elseif lang == "ar" then
        return {
            dialogTitle = "متتبع الموقع",
            famousHeader = "الأماكن الشهيرة القريبة منك (نقاط التوصيل):",
            searchingFamous = "جارٍ البحث عن الأماكن الشهيرة القريبة...",
            noFamousFound = "لم يتم العثور على أماكن شهيرة قريبة في هذه المنطقة",
            away = "متر",
            fullAddr = "العنوان الكامل",
            house = "رقم المنزل / المبنى",
            street = "الشارع",
            area = "الحي / المنطقة",
            city = "المدينة",
            district = "المقاطعة",
            province = "المحافظة / الولاية",
            postal = "الرمز البريدي",
            country = "الدولة",
            acc = "الدقة",
            meters = "متر",
            waShareBtn = "Direct WhatsApp Share (مشاركة عبر واتساب)",
            copyAll = "نسخ العنوان الكامل",
            copied = "تم النسخ: ",
            copiedAll = "تم نسخ تفاصيل الموقع بالكامل إلى الحافظة.",
            langBtn = "Languages (اللغات)",
            feedbackBtn = "Feedback & Support",
            socialBtn = "Social Support",
            aboutBtn = "About",
            exitBtn = "Exit",
            closed = "تم الإغلاق.",
            noAddr = "تعذر جلب تفاصيل العنوان بهذه اللغة."
        }
    elseif lang == "hi" then
        return {
            dialogTitle = "लोकेशन ट्रैकर",
            famousHeader = "आपके आस-पास प्रसिद्ध स्थान (पार्सल / डिलीवरी पॉइंट्स):",
            searchingFamous = "आस-पास के प्रसिद्ध स्थान खोजे जा रहे हैं...",
            noFamousFound = "इस क्षेत्र में नज़दीकी प्रसिद्ध स्थानों की जानकारी उपलब्ध नहीं है",
            away = "मीटर दूर",
            fullAddr = "पूरा पता",
            house = "मकान / भवन संख्या",
            street = "गली / सड़क",
            area = "क्षेत्र / मोहल्ला",
            city = "शहर",
            district = "जिला",
            province = "राज्य / प्रांत",
            postal = "पिन कोड",
            country = "देश",
            acc = "सटीकता (Accuracy)",
            meters = "मीटर",
            waShareBtn = "Direct WhatsApp Share (व्हाट्सएप पर शेयर करें)",
            copyAll = "पूरा पता कॉपी करें",
            copied = "कॉपी हो गया: ",
            copiedAll = "पूरा स्थान विवरण क्लिपबोर्ड पर कॉपी हो गया है।",
            langBtn = "Languages (भाषाएं)",
            feedbackBtn = "Feedback & Support",
            socialBtn = "Social Support",
            aboutBtn = "About",
            exitBtn = "Exit",
            closed = "बंद कर दिया गया।",
            noAddr = "इस भाषा में पते का विवरण प्राप्त नहीं हो सका।"
        }
    else
        return {
            dialogTitle = "Location Tracker",
            famousHeader = "Famous Places Around Your Area (Delivery & Parcel Points):",
            searchingFamous = "Searching famous places around your area...",
            noFamousFound = "No nearby famous places listed in this area",
            away = "meters away",
            fullAddr = "Full Address",
            house = "House / Building No",
            street = "Street / Road",
            area = "Area / Locality",
            city = "City",
            district = "District",
            province = "Province / State",
            postal = "Postal Code",
            country = "Country",
            acc = "Accuracy",
            meters = "meters",
            waShareBtn = "Direct WhatsApp Share",
            copyAll = "Copy Full Address",
            copied = "Copied: ",
            copiedAll = "Full location details copied to clipboard.",
            langBtn = "Languages",
            feedbackBtn = "Feedback & Support",
            socialBtn = "Social Support",
            aboutBtn = "About",
            exitBtn = "Exit",
            closed = "Closed.",
            noAddr = "Address details could not be retrieved in this language."
        }
    end
end

local function showErrorDialog(errMsg)
    pcall(function()
        local builder = createDarkBuilder()
        builder.setTitle("Runtime Error")
        builder.setMessage(tostring(errMsg))
        builder.setPositiveButton("Copy", function(dialog, which)
            local cm = service.getSystemService(Context.CLIPBOARD_SERVICE)
            cm.setPrimaryClip(ClipData.newPlainText("Error", tostring(errMsg)))
            service.speak("Error copied")
        end)
        builder.setNegativeButton("Exit", nil)
        local dialog = builder.create()
        dialog.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
        dialog.show()
    end)
end

-- Restore Main Dialog cleanly when sub-dialog closes
local function attachSubDialogBehavior(subDialog)
    if mainDialog then
        pcall(function() mainDialog.hide() end)
    end
    subDialog.setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
        onDismiss = function(d)
            if not isClosingEntireApp and mainDialog then
                pcall(function() mainDialog.show() end)
            end
        end
    }))
end

-- Dismiss all active dialogs and open external URL
local function openUrlAndCloseApp(urlStr, activeSubDialog)
    isClosingEntireApp = true
    pcall(function()
        if activeSubDialog then
            activeSubDialog.dismiss()
        end
        if mainDialog then
            mainDialog.dismiss()
            mainDialog = nil
        end
    end)
    pcall(function()
        local intent = Intent(Intent.ACTION_VIEW, Uri.parse(urlStr))
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        service.startActivity(intent)
    end)
end

-- Direct WhatsApp Share Function
local function shareDirectlyToWhatsApp(shareText)
    isClosingEntireApp = true
    pcall(function()
        if mainDialog then
            mainDialog.dismiss()
            mainDialog = nil
        end
    end)

    local sent = pcall(function()
        local waIntent = Intent(Intent.ACTION_SEND)
        waIntent.setType("text/plain")
        waIntent.setPackage("com.whatsapp")
        waIntent.putExtra(Intent.EXTRA_TEXT, shareText)
        waIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        service.startActivity(waIntent)
    end)

    if not sent then
        local sentBiz = pcall(function()
            local waBizIntent = Intent(Intent.ACTION_SEND)
            waBizIntent.setType("text/plain")
            waBizIntent.setPackage("com.whatsapp.w4b")
            waBizIntent.putExtra(Intent.EXTRA_TEXT, shareText)
            waBizIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            service.startActivity(waBizIntent)
        end)

        if not sentBiz then
            pcall(function()
                local fallbackIntent = Intent(Intent.ACTION_SEND)
                fallbackIntent.setType("text/plain")
                fallbackIntent.putExtra(Intent.EXTRA_TEXT, shareText)
                local chooser = Intent.createChooser(fallbackIntent, "Share Location")
                chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                service.startActivity(chooser)
            end)
        end
    end
end

-- Feedback & Support Dialog
local function showFeedbackDialog()
    local fbDialog = nil
    local builder = createDarkBuilder()
    builder.setTitle("Feedback & Support")

    local scrollView = ScrollView(service)
    local layout = LinearLayout(service)
    layout.setOrientation(LinearLayout.VERTICAL)
    layout.setPadding(40, 30, 40, 30)

    local headingTv = TextView(service)
    headingTv.setText(APP_HEADER .. "\nFeedback & Support")
    headingTv.setTextSize(18)
    headingTv.setTextColor(Color.WHITE)
    headingTv.setPadding(10, 10, 10, 15)
    headingTv.setFocusable(true)
    layout.addView(headingTv)

    local infoTv = TextView(service)
    infoTv.setText("For bug reports, feature suggestions, or technical assistance, contact our official WhatsApp support:")
    infoTv.setTextSize(16)
    infoTv.setTextColor(Color.WHITE)
    infoTv.setPadding(10, 10, 10, 20)
    infoTv.setFocusable(true)
    layout.addView(infoTv)

    local waBtn = Button(service)
    waBtn.setText("WhatsApp Support: +92 314 5406759")
    waBtn.setOnClickListener(function()
        openUrlAndCloseApp("https://wa.me/923145406759", fbDialog)
    end)
    layout.addView(waBtn)

    local copyNumBtn = Button(service)
    copyNumBtn.setText("Copy WhatsApp Number (03145406759)")
    copyNumBtn.setOnClickListener(function()
        local cm = service.getSystemService(Context.CLIPBOARD_SERVICE)
        cm.setPrimaryClip(ClipData.newPlainText("WhatsApp Number", "03145406759"))
        service.speak("WhatsApp number copied.")
    end)
    layout.addView(copyNumBtn)

    local backBtn = Button(service)
    backBtn.setText("Back")
    backBtn.setOnClickListener(function()
        if fbDialog then fbDialog.dismiss() end
    end)
    layout.addView(backBtn)

    scrollView.addView(layout)
    builder.setView(scrollView)
    fbDialog = builder.create()
    fbDialog.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
    attachSubDialogBehavior(fbDialog)
    fbDialog.show()
    service.postSpeak(400, "Location Tracker for version 1.1 developed by All Technology Update, Pakistan. Feedback and Support.")
end

-- Social Support Dialog
local function showSocialSupportDialog()
    local socDialog = nil
    local builder = createDarkBuilder()
    builder.setTitle("Social Support - All Technology Update 🇵🇰")

    local scrollView = ScrollView(service)
    local layout = LinearLayout(service)
    layout.setOrientation(LinearLayout.VERTICAL)
    layout.setPadding(40, 30, 40, 30)

    local descTv = TextView(service)
    descTv.setText("Join and follow All Technology Update on our official platforms for tutorials, plugins, and updates:")
    descTv.setTextSize(16)
    descTv.setTextColor(Color.WHITE)
    descTv.setPadding(10, 10, 10, 20)
    descTv.setFocusable(true)
    layout.addView(descTv)

    local ytBtn = Button(service)
    ytBtn.setText("All Technology Update - YouTube Channel")
    ytBtn.setOnClickListener(function()
        openUrlAndCloseApp("https://www.youtube.com/@0786-e9u", socDialog)
    end)
    layout.addView(ytBtn)

    local waChannelBtn = Button(service)
    waChannelBtn.setText("All Technology Update - WhatsApp Channel")
    waChannelBtn.setOnClickListener(function()
        openUrlAndCloseApp("https://whatsapp.com/channel/0029Vb8tKjlK0IBnVVzfv50a", socDialog)
    end)
    layout.addView(waChannelBtn)

    local waGroupBtn = Button(service)
    waGroupBtn.setText("All Technology Update - WhatsApp Group")
    waGroupBtn.setOnClickListener(function()
        openUrlAndCloseApp("https://chat.whatsapp.com/JGz8fgOFXth9cTWh3IRF7s?s=cl&p=a&iam=2", socDialog)
    end)
    layout.addView(waGroupBtn)

    local backBtn = Button(service)
    backBtn.setText("Back")
    backBtn.setOnClickListener(function()
        if socDialog then socDialog.dismiss() end
    end)
    layout.addView(backBtn)

    scrollView.addView(layout)
    builder.setView(scrollView)
    socDialog = builder.create()
    socDialog.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
    attachSubDialogBehavior(socDialog)
    socDialog.show()
    service.postSpeak(400, "Social Support. Follow All Technology Update on YouTube, WhatsApp Channel, and WhatsApp Group.")
end

-- About Dialog (Version 1.1 What's New)
local function showAboutDialog()
    local aboutDialog = nil
    local builder = createDarkBuilder()
    builder.setTitle("About Location Tracker")

    local scrollView = ScrollView(service)
    local layout = LinearLayout(service)
    layout.setOrientation(LinearLayout.VERTICAL)
    layout.setPadding(40, 30, 40, 30)

    local aboutText = [[Location Tracker Version 1.1 - Developed by All Technology Update 🇵🇰
Project: Noman Khan
Present: Pakistan 🇵🇰

What's New in Version 1.1:
1. Instant Zero-Hang Launch: Eliminated UI freezing and delays by loading the location dialog immediately and fetching nearby places asynchronously without blocking Jieshuo.
2. Famous Places Around Your Area (Delivery & Parcel Points): Automatically scans a 1 km radius around your location and lists the exact names, categories, and distances (in meters) of nearby famous mosques, hospitals, clinics, pharmacies, schools, banks, markets, petrol pumps, and bus stops—each on a separate swipeable item for effortless parcel and delivery guidance.
3. Direct WhatsApp Share: Share your complete address, nearby famous places, and live Google Maps link directly to WhatsApp with a single tap.
4. Accessibility & Stability Upgrades:
   - High-contrast dark theme locked for clear visibility on all phones.
   - Smart filtering removes raw map codes so only clean, real place names are shown.
   - Clean non-repetitive speech summary and smooth sub-dialog focus navigation.
   - Default English interface with support for 40+ global and regional languages.]]

    local tv = TextView(service)
    tv.setText(aboutText)
    tv.setTextSize(16)
    tv.setTextColor(Color.WHITE)
    tv.setPadding(10, 10, 10, 25)
    tv.setFocusable(true)
    layout.addView(tv)

    local backBtn = Button(service)
    backBtn.setText("Back")
    backBtn.setOnClickListener(function()
        if aboutDialog then aboutDialog.dismiss() end
    end)
    layout.addView(backBtn)

    scrollView.addView(layout)
    builder.setView(scrollView)
    aboutDialog = builder.create()
    aboutDialog.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
    attachSubDialogBehavior(aboutDialog)
    aboutDialog.show()
    service.postSpeak(400, "Location Tracker for version 1.1 developed by All Technology Update, Pakistan. Project Noman Khan.")
end

-- Forward Reference
local renderLocationInSelectedLanguage

-- Languages Selection Dialog
local function showLanguagesDialog()
    local langDialog = nil
    local builder = createDarkBuilder()
    builder.setTitle("Select Language")

    local scrollView = ScrollView(service)
    local layout = LinearLayout(service)
    layout.setOrientation(LinearLayout.VERTICAL)
    layout.setPadding(35, 25, 35, 25)

    for _, item in ipairs(languagesList) do
        local btn = Button(service)
        btn.setText(item.name)
        btn.setOnClickListener(function()
            selectedLangCode = item.code
            selectedCountryCode = item.country
            isClosingEntireApp = true
            if langDialog then langDialog.dismiss() end
            if mainDialog then
                mainDialog.dismiss()
                mainDialog = nil
            end
            isClosingEntireApp = false
            service.speak("Language changed to " .. item.name)
            renderLocationInSelectedLanguage()
        end)
        layout.addView(btn)
    end

    local backBtn = Button(service)
    backBtn.setText("Back")
    backBtn.setOnClickListener(function()
        if langDialog then langDialog.dismiss() end
    end)
    layout.addView(backBtn)

    scrollView.addView(layout)
    builder.setView(scrollView)
    langDialog = builder.create()
    langDialog.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
    attachSubDialogBehavior(langDialog)
    langDialog.show()
    service.postSpeak(400, "Languages list opened. Swipe to choose a language.")
end

-- Helper to add a swipeable, tap-to-copy TextView row
local function addCopyableRow(parentLayout, textStr, copiedPrefix)
    local tv = TextView(service)
    tv.setText(textStr)
    tv.setTextSize(17)
    tv.setTextColor(Color.WHITE)
    tv.setPadding(15, 16, 15, 16)
    tv.setFocusable(true)
    tv.setClickable(true)
    tv.setOnClickListener(function()
        local cm = service.getSystemService(Context.CLIPBOARD_SERVICE)
        cm.setPrimaryClip(ClipData.newPlainText("Location Detail", textStr))
        service.speak(copiedPrefix .. textStr)
    end)
    parentLayout.addView(tv)
end

-- Non-blocking Async Nearby Famous Places Loader (Zero Hang!)
local function loadNearbyFamousPlacesAsync(lat, lon, famousContainer, labels, baseAddressLines, onCompleteUpdateCopyText)
    local foundPlaces = {}
    local seenNames = {}

    local function addPlace(rawName, rawCat, distMeters)
        if not isValidPlaceName(rawName) then return end
        local cleanName = string.gsub(tostring(rawName), "^%s*(.-)%s*$", "%1")
        local key = string.lower(cleanName)
        if seenNames[key] then return end
        seenNames[key] = true
        table.insert(foundPlaces, {
            name = cleanName,
            category = formatCategoryName(rawCat),
            dist = distMeters or 999999
        })
    end

    local function renderResultsToUI()
        if isClosingEntireApp or not mainDialog then return end
        pcall(function()
            famousContainer.removeAllViews()

            local headerTv = TextView(service)
            headerTv.setText(labels.famousHeader)
            headerTv.setTextSize(17)
            headerTv.setTextColor(Color.WHITE)
            headerTv.setPadding(15, 16, 15, 10)
            headerTv.setFocusable(true)
            famousContainer.addView(headerTv)

            local famousLinesForCopy = {labels.famousHeader}

            if #foundPlaces > 0 then
                table.sort(foundPlaces, function(a, b)
                    return a.dist < b.dist
                end)

                local maxItems = math.min(#foundPlaces, 8)
                for i = 1, maxItems do
                    local p = foundPlaces[i]
                    local lineStr = ""
                    if p.dist < 5000 then
                        lineStr = string.format("%d. %s (%s) - ~%d %s", i, p.name, p.category, p.dist, labels.away)
                    else
                        lineStr = string.format("%d. %s (%s)", i, p.name, p.category)
                    end
                    addCopyableRow(famousContainer, lineStr, labels.copied)
                    table.insert(famousLinesForCopy, lineStr)
                end

                local topSummary = foundPlaces[1].name .. " (" .. foundPlaces[1].category .. ")"
                if foundPlaces[2] then
                    topSummary = topSummary .. ", and " .. foundPlaces[2].name .. " (" .. foundPlaces[2].category .. ")"
                end
                service.speak("Nearby famous places found: " .. topSummary)
            else
                local emptyTv = TextView(service)
                emptyTv.setText(labels.noFamousFound)
                emptyTv.setTextSize(16)
                emptyTv.setTextColor(Color.LTGRAY)
                emptyTv.setPadding(15, 12, 15, 16)
                emptyTv.setFocusable(true)
                famousContainer.addView(emptyTv)
                table.insert(famousLinesForCopy, labels.noFamousFound)
            end

            local combined = {APP_HEADER}
            for _, l in ipairs(famousLinesForCopy) do table.insert(combined, l) end
            table.insert(combined, "---")
            for _, l in ipairs(baseAddressLines) do table.insert(combined, l) end
            onCompleteUpdateCopyText(table.concat(combined, "\n"))
        end)
    end

    local hasHttp = false
    pcall(function()
        if Http and Http.get then hasHttp = true end
    end)

    if hasHttp then
        local photonUrl = string.format("https://photon.komoot.io/reverse?lat=%.6f&lon=%.6f&limit=15", lat, lon)
        pcall(function()
            Http.get(photonUrl, nil, "UTF-8", nil, function(code, content)
                if code == 200 and content then
                    pcall(function()
                        local root = JSONObject(tostring(content))
                        local features = root.getJSONArray("features")
                        for i = 0, features.length() - 1 do
                            local feat = features.getJSONObject(i)
                            local props = feat.getJSONObject("properties")
                            local geom = feat.getJSONObject("geometry")
                            local coords = geom.getJSONArray("coordinates")
                            local pLon = coords.getDouble(0)
                            local pLat = coords.getDouble(1)

                            local pName = props.has("name") and tostring(props.getString("name")) or ""
                            local pType = ""
                            if props.has("osm_value") then
                                pType = tostring(props.getString("osm_value"))
                            elseif props.has("type") then
                                pType = tostring(props.getString("type"))
                            end

                            if pName ~= "" and pType ~= "house" and pType ~= "residential" and pType ~= "service" and pType ~= "unclassified" then
                                local d = calculateDistanceMeters(lat, lon, pLat, pLon)
                                addPlace(pName, pType, d)
                            end
                        end
                    end)
                end

                local overpassQuery = string.format(
                    '[out:json][timeout:4];(nwr(around:1000,%.6f,%.6f)["name"]["amenity"];nwr(around:1000,%.6f,%.6f)["name"]["shop"];nwr(around:1000,%.6f,%.6f)["name"]["leisure"];nwr(around:1000,%.6f,%.6f)["name"]["highway"="bus_stop"];);out center 30;',
                    lat, lon, lat, lon, lat, lon, lat, lon
                )
                local overpassUrl = "https://overpass-api.de/api/interpreter?data=" .. URLEncoder.encode(overpassQuery, "UTF-8")

                Http.get(overpassUrl, nil, "UTF-8", nil, function(code2, content2)
                    if code2 == 200 and content2 then
                        pcall(function()
                            local rootObj = JSONObject(tostring(content2))
                            local elements = rootObj.getJSONArray("elements")
                            for i = 0, elements.length() - 1 do
                                local el = elements.getJSONObject(i)
                                if el.has("tags") then
                                    local tags = el.getJSONObject("tags")
                                    if tags.has("name") then
                                        local placeName = tostring(tags.getString("name"))
                                        local pLat, pLon = nil, nil
                                        if el.has("lat") and el.has("lon") then
                                            pLat = el.getDouble("lat")
                                            pLon = el.getDouble("lon")
                                        elseif el.has("center") then
                                            local center = el.getJSONObject("center")
                                            pLat = center.getDouble("lat")
                                            pLon = center.getDouble("lon")
                                        end
                                        if pLat and pLon then
                                            local cat = "Famous Place"
                                            if tags.has("amenity") then cat = tostring(tags.getString("amenity"))
                                            elseif tags.has("shop") then cat = tostring(tags.getString("shop"))
                                            elseif tags.has("leisure") then cat = tostring(tags.getString("leisure"))
                                            elseif tags.has("highway") then cat = tostring(tags.getString("highway"))
                                            end
                                            local dist = calculateDistanceMeters(lat, lon, pLat, pLon)
                                            addPlace(placeName, cat, dist)
                                        end
                                    end
                                end
                            end
                        end)
                    end
                    renderResultsToUI()
                end)
            end)
        end)
    else
        renderResultsToUI()
    end
end

-- Main Location Dialog (Opens Instantly with Zero Lag!)
renderLocationInSelectedLanguage = function()
    local ok, err = pcall(function()
        isClosingEntireApp = false
        local labels = getLabels(selectedLangCode)
        local targetLocale = Locale(selectedLangCode, selectedCountryCode)

        local addressItems = {}
        local spokenDetails = {}

        local fullAddress = ""
        local houseNumber = ""
        local street = ""
        local area = ""
        local city = ""
        local district = ""
        local province = ""
        local postalCode = ""
        local country = ""

        pcall(function()
            local geocoder = Geocoder(service, targetLocale)
            local addresses = geocoder.getFromLocation(currentLat, currentLon, 5)

            if addresses and addresses.size() > 0 then
                local addr = addresses.get(0)
                fullAddress = addr.getAddressLine(0) or ""
                houseNumber = addr.getSubThoroughfare() or ""
                street = addr.getThoroughfare() or ""
                area = addr.getSubLocality() or ""
                city = addr.getLocality() or ""
                district = addr.getSubAdminArea() or ""
                province = addr.getAdminArea() or ""
                postalCode = addr.getPostalCode() or ""
                country = addr.getCountryName() or ""
            end
        end)

        if fullAddress ~= "" then
            table.insert(addressItems, labels.fullAddr .. ": " .. fullAddress)
            table.insert(spokenDetails, labels.fullAddr .. ": " .. fullAddress)
        else
            table.insert(addressItems, labels.noAddr)
            table.insert(spokenDetails, labels.noAddr)
        end

        if houseNumber ~= "" then table.insert(addressItems, labels.house .. ": " .. houseNumber) end
        if street ~= "" then table.insert(addressItems, labels.street .. ": " .. street) end
        if area ~= "" then table.insert(addressItems, labels.area .. ": " .. area) end
        if city ~= "" then table.insert(addressItems, labels.city .. ": " .. city) end
        if district ~= "" then table.insert(addressItems, labels.district .. ": " .. district) end
        if province ~= "" then table.insert(addressItems, labels.province .. ": " .. province) end
        if postalCode ~= "" then table.insert(addressItems, labels.postal .. ": " .. postalCode) end
        if country ~= "" then table.insert(addressItems, labels.country .. ": " .. country) end

        local latLine = string.format("Latitude: %.6f", currentLat)
        local lonLine = string.format("Longitude: %.6f", currentLon)
        local accLine = string.format("%s: ~%d %s", labels.acc, currentAccuracy, labels.meters)
        local mapsLink = string.format("Google Maps: https://maps.google.com/?q=%.6f,%.6f", currentLat, currentLon)

        table.insert(addressItems, latLine)
        table.insert(addressItems, lonLine)
        table.insert(addressItems, accLine)
        table.insert(addressItems, mapsLink)

        latestFullCopyText = APP_HEADER .. "\n" .. table.concat(addressItems, "\n")

        local builder = createDarkBuilder()
        builder.setTitle(labels.dialogTitle)

        local scrollView = ScrollView(service)
        local mainLayout = LinearLayout(service)
        mainLayout.setOrientation(LinearLayout.VERTICAL)
        mainLayout.setPadding(40, 30, 40, 30)

        -- Top Header
        local topHeaderTv = TextView(service)
        topHeaderTv.setText(APP_HEADER)
        topHeaderTv.setTextSize(18)
        topHeaderTv.setTextColor(Color.WHITE)
        topHeaderTv.setPadding(15, 10, 15, 16)
        topHeaderTv.setFocusable(true)
        mainLayout.addView(topHeaderTv)

        -- Dynamic Container for Famous Places Around Your Area
        local famousContainer = LinearLayout(service)
        famousContainer.setOrientation(LinearLayout.VERTICAL)

        local loadingFamousTv = TextView(service)
        loadingFamousTv.setText(labels.searchingFamous)
        loadingFamousTv.setTextSize(16)
        loadingFamousTv.setTextColor(Color.LTGRAY)
        loadingFamousTv.setPadding(15, 12, 15, 16)
        loadingFamousTv.setFocusable(true)
        famousContainer.addView(loadingFamousTv)
        mainLayout.addView(famousContainer)

        -- Individual Swipeable Address Lines
        for _, line in ipairs(addressItems) do
            addCopyableRow(mainLayout, line, labels.copied)
        end

        -- Direct WhatsApp Share Button
        local waShareBtn = Button(service)
        waShareBtn.setText(labels.waShareBtn)
        waShareBtn.setOnClickListener(function()
            shareDirectlyToWhatsApp(latestFullCopyText)
        end)
        mainLayout.addView(waShareBtn)

        -- Copy Full Address Button
        local copyBtn = Button(service)
        copyBtn.setText(labels.copyAll)
        copyBtn.setOnClickListener(function()
            local cm = service.getSystemService(Context.CLIPBOARD_SERVICE)
            cm.setPrimaryClip(ClipData.newPlainText("Full Location", latestFullCopyText))
            service.speak(labels.copiedAll)
        end)
        mainLayout.addView(copyBtn)

        -- Languages Button
        local langBtn = Button(service)
        langBtn.setText(labels.langBtn)
        langBtn.setOnClickListener(function()
            showLanguagesDialog()
        end)
        mainLayout.addView(langBtn)

        -- Feedback & Support Button
        local feedbackBtn = Button(service)
        feedbackBtn.setText(labels.feedbackBtn)
        feedbackBtn.setOnClickListener(function()
            showFeedbackDialog()
        end)
        mainLayout.addView(feedbackBtn)

        -- Social Support Button
        local socialBtn = Button(service)
        socialBtn.setText(labels.socialBtn)
        socialBtn.setOnClickListener(function()
            showSocialSupportDialog()
        end)
        mainLayout.addView(socialBtn)

        -- About Button
        local aboutBtn = Button(service)
        aboutBtn.setText(labels.aboutBtn)
        aboutBtn.setOnClickListener(function()
            showAboutDialog()
        end)
        mainLayout.addView(aboutBtn)

        -- Exit Button
        local exitBtn = Button(service)
        exitBtn.setText(labels.exitBtn)
        exitBtn.setOnClickListener(function()
            isClosingEntireApp = true
            if mainDialog then
                mainDialog.dismiss()
                mainDialog = nil
            end
            service.speak(labels.closed)
        end)
        mainLayout.addView(exitBtn)

        scrollView.addView(mainLayout)
        builder.setView(scrollView)
        builder.setCancelable(true)

        mainDialog = builder.create()
        mainDialog.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
        mainDialog.show()

        local coordSpoken = string.format("%s %d %s.", labels.acc, currentAccuracy, labels.meters)
        local finalSpoken = table.concat(spokenDetails, ". ") .. ". " .. coordSpoken
        service.postSpeak(550, finalSpoken)

        -- Start Non-Blocking Async Nearby Famous Places Lookup
        loadNearbyFamousPlacesAsync(currentLat, currentLon, famousContainer, labels, addressItems, function(updatedText)
            latestFullCopyText = updatedText
        end)
    end)

    if not ok then
        showErrorDialog(err)
    end
end

-- Main Entry Execution
local ok, mainErr = pcall(function()
    service.vibrate(50)
    service.playSoundTick()
    service.speak("Location Tracker version 1.1. Getting your location.")

    -- 1. Check Android Location Permission
    if Build.VERSION.SDK_INT >= 23 then
        local finePerm = service.checkSelfPermission("android.permission.ACCESS_FINE_LOCATION")
        local coarsePerm = service.checkSelfPermission("android.permission.ACCESS_COARSE_LOCATION")
        if finePerm ~= 0 and coarsePerm ~= 0 then
            service.beep()
            service.speak("Location permission is not granted to Jieshuo. Please allow Location permission in Android app settings.")
            return
        end
    end

    local locationManager = service.getSystemService(Context.LOCATION_SERVICE)

    -- 2. Check if GPS or Network Provider is enabled
    local isGpsOn = false
    local isNetOn = false
    pcall(function() isGpsOn = locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER) end)
    pcall(function() isNetOn = locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER) end)

    if not isGpsOn and not isNetOn then
        service.beep()
        service.speak("Device location is turned off. Please turn on Location from quick settings and try again.")
        return
    end

    -- 3. Check cached location first for instant startup
    local gpsLocation = nil
    local netLocation = nil
    pcall(function()
        if isGpsOn then gpsLocation = locationManager.getLastKnownLocation(LocationManager.GPS_PROVIDER) end
    end)
    pcall(function()
        if isNetOn then netLocation = locationManager.getLastKnownLocation(LocationManager.NETWORK_PROVIDER) end
    end)

    local bestLocation = nil
    if gpsLocation and netLocation then
        if gpsLocation.getTime() > netLocation.getTime() then
            bestLocation = gpsLocation
        else
            bestLocation = netLocation
        end
    elseif gpsLocation then
        bestLocation = gpsLocation
    elseif netLocation then
        bestLocation = netLocation
    end

    if bestLocation then
        currentLat = bestLocation.getLatitude()
        currentLon = bestLocation.getLongitude()
        currentAccuracy = math.floor(bestLocation.getAccuracy())
        renderLocationInSelectedLanguage()
    else
        -- 4. Fast Live GPS / Network Fix Fallback
        local resolved = false
        local liveListener = nil
        local timeoutHandler = Handler(Looper.getMainLooper())

        liveListener = luajava.createProxy("android.location.LocationListener", {
            onLocationChanged = function(loc)
                if not resolved and loc then
                    resolved = true
                    pcall(function() locationManager.removeUpdates(liveListener) end)
                    currentLat = loc.getLatitude()
                    currentLon = loc.getLongitude()
                    currentAccuracy = math.floor(loc.getAccuracy())
                    renderLocationInSelectedLanguage()
                end
            end,
            onStatusChanged = function(p, s, e) end,
            onProviderEnabled = function(p) end,
            onProviderDisabled = function(p) end
        })

        pcall(function()
            if isNetOn then
                locationManager.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 0, 0, liveListener, Looper.getMainLooper())
            end
            if isGpsOn then
                locationManager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 0, 0, liveListener, Looper.getMainLooper())
            end
        end)

        timeoutHandler.postDelayed(luajava.createProxy("java.lang.Runnable", {
            run = function()
                if not resolved then
                    resolved = true
                    pcall(function() locationManager.removeUpdates(liveListener) end)
                    service.beep()
                    service.speak("Unable to acquire GPS signal right now. Please move near a window or open area and try again.")
                end
            end
        }), 6000)
    end
end)

if not ok then
    showErrorDialog(mainErr)
end

return true
