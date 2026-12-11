Config = {}

-- ============================================================
--  Framework
--  'auto'   -> detects es_extended or qb-core automatically
--  'esx'    -> force ESX
--  'qbcore' -> force QBCore
-- ============================================================
Config.Framework = 'auto'

-- ============================================================
--  Access control
--  Job name => minimum grade required
-- ============================================================
Config.AuthorizedJobs = {
    lawyer = { minGrade = 0 },
    -- judge = { minGrade = 0 },
}

-- Jobs allowed to inspect (verify) another player's lawyer card
Config.VerifyJobs = {
    police = { minGrade = 0 },
    lawyer = { minGrade = 0 },
    -- sheriff = { minGrade = 0 },
}

-- Extra identifiers that always get a card (useful for owners / special members)
-- Example: ['license:110000000000000'] = { rank = 3 }
Config.Whitelist = {}

-- ============================================================
--  Inventory item (optional convenience, job still required)
-- ============================================================
Config.UseItem = true
Config.ItemName = 'lawyer_card'
-- When true, holding the item grants access even without the job
Config.ItemGrantsAccess = false

-- ============================================================
--  Card validity & throttling
-- ============================================================
Config.ValidityYears = 4
Config.CooldownMs = 1500
Config.VerifyCooldownMs = 3000

-- ============================================================
--  Commands
-- ============================================================
Config.Commands = {
    card = { 'lawyer', 'بطاقة' },
    verify = { 'checklawyer', 'تحقق' },
}

-- ============================================================
--  Ranks by job grade (highest matching grade wins)
-- ============================================================
Config.Ranks = {
    [0] = { ar = 'محامٍ متدرب', en = 'Trainee Lawyer' },
    [1] = { ar = 'محامٍ', en = 'Lawyer' },
    [2] = { ar = 'محامٍ أول', en = 'Senior Lawyer' },
    [3] = { ar = 'شريك', en = 'Partner' },
    [4] = { ar = 'شريك إداري', en = 'Managing Partner' },
}
Config.DefaultRank = { ar = 'محامٍ', en = 'Lawyer' }

-- ============================================================
--  Branding shown on the card
-- ============================================================
Config.Branding = {
    firmAr = 'مكتب العدالة للمحاماة والاستشارات القانونية',
    firmLatin = 'AL-ADALAH LAW FIRM',
    barAr = 'الهيئة العامة للمحامين',
    barLatin = 'GENERAL BAR ASSOCIATION',
    motto = 'العدالة أساس الملك',
    website = 'www.al-adalah.law',
    phone = '+966 11 000 0000',
}

-- ============================================================
--  Theme (hex colours only) - fed to the NUI as CSS variables
-- ============================================================
Config.Theme = {
    accent = '#d4b25f',
    accentSoft = '#f7e7b0',
    cardFrom = '#0d1b2e',
    cardTo = '#050b14',
    ink = '#f6f1e3',
}

-- ============================================================
--  Holder photo
--  Reads the mugshot from the framework database when available.
--  baseUrl is prefixed to relative paths (e.g. a CDN url).
-- ============================================================
Config.Photo = {
    enabled = true,
    baseUrl = '',
}

-- ============================================================
--  UI labels (Arabic + English)
-- ============================================================
Config.Labels = {
    frontTitle      = { ar = 'بطاقة عضوية المحاماة', en = 'MEMBERSHIP CARD' },
    license         = { ar = 'رقم الترخيص', en = 'LICENSE NO.' },
    issued          = { ar = 'تاريخ الإصدار', en = 'ISSUED' },
    expires         = { ar = 'تاريخ الانتهاء', en = 'EXPIRES' },
    rank            = { ar = 'الدرجة', en = 'RANK' },
    signature       = { ar = 'التوقيع المعتمد', en = 'AUTHORIZED SIGNATURE' },
    security        = { ar = 'رمز التحقق', en = 'SECURITY CODE' },
    serial          = { ar = 'الرقم التسلسلي', en = 'SERIAL' },
    verified        = { ar = 'موثّقة', en = 'VERIFIED' },
    expired         = { ar = 'منتهية الصلاحية', en = 'EXPIRED' },
    affirmation     = {
        ar = 'حامل هذه البطاقة محامٍ مقيد لدى الهيئة العامة للمحامين',
        en = 'The bearer is a lawyer enrolled with the General Bar Association',
    },
    backTitle       = { ar = 'بيانات الترخيص', en = 'LICENSE DETAILS' },
    name            = { ar = 'الاسم', en = 'NAME' },
    firm            = { ar = 'المكتب', en = 'FIRM' },
    contact         = { ar = 'للتحقق والاتصال', en = 'VERIFY & CONTACT' },
    termsTitle      = { ar = 'شروط الاستخدام', en = 'TERMS OF USE' },
    termsBody       = {
        ar = 'هذه البطاقة ملك للهيئة العامة للمحامين ويجب إبرازها عند الطلب. لا يجوز نسخها أو تعديلها أو استخدامها من قبل أي شخص آخر. في حال العثور عليها يرجى تسليمها لأقرب مكتب للهيئة.',
        en = 'This card remains the property of the General Bar Association and must be presented on demand. Copying, altering or use by any other person is prohibited. If found, please return it to the nearest Bar Association office.',
    },
    flipHint        = { ar = 'انقر على البطاقة لقلبها', en = 'Click the card to flip' },
    close           = { ar = 'إغلاق', en = 'Close' },
}

-- ============================================================
--  Server messages
-- ============================================================
Config.Messages = {
    notReady        = 'نظام البطاقات غير جاهز بعد، حاول بعد لحظات.',
    notAuthorized   = 'لا تملك صلاحية استخدام بطاقة المحاماة.',
    cooldown        = 'الرجاء الانتظار قبل فتح البطاقة مرة أخرى.',
    invalidTarget   = 'رقم اللاعب غير صالح.',
    playerNotFound  = 'لا يوجد لاعب بهذا الرقم.',
    targetNoCard    = 'هذا اللاعب لا يملك بطاقة محاماة.',
    verifyDenied    = 'لا تملك صلاحية التحقق من البطاقات.',
    verifyCooldown  = 'الرجاء الانتظار قبل إجراء تحقق جديد.',
    usageVerify     = 'الاستخدام: /تحقق [رقم اللاعب]',
    suggestionCard  = 'عرض بطاقة المحاماة الخاصة بك',
    suggestionVerify = 'التحقق من بطاقة محاماة لاعب آخر',
}
