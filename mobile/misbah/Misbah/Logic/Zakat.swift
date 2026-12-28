import Foundation

/// حاسبة الزكاة: ربع العشر إذا بلغ المال النصاب ودار عليه الحول
struct Zakat: Codable, Equatable {
    /// نصاب الذهب 85 جرام خالص، والفضة 595 جرام خالصة
    static let goldNisab = 85.0, silverNisab = 595.0, rate = 0.025

    var cash = 0.0                            // نقد وحسابات
    var gold24 = 0.0, gold22 = 0.0, gold21 = 0.0, gold18 = 0.0   // جرامات الذهب المعد للادخار أو التجارة
    var silver = 0.0                          // جرامات الفضة
    var stocks = 0.0                          // أسهم وصناديق للمتاجرة، بقيمتها اليوم
    var trade = 0.0                           // بضاعة للبيع، بسعر اليوم
    var owed = 0.0                            // ديون لك مرجوّة
    var debts = 0.0                           // ديون حالّة عليك
    var minusDebts = false                    // تخصم الديون (فيها خلاف، فالخيار له)
    var goldPrice = 0.0                       // سعر جرام الذهب عيار 24
    var silverPrice = 0.0
    var bySilver = false                      // نصاب النقد بالفضة (الأحظ للفقراء)
    var people = 1                            // لزكاة الفطر

    /// وزن الذهب الخالص من كل العيارات
    var pureGold: Double { gold24 + gold22 * 22 / 24 + gold21 * 21 / 24 + gold18 * 18 / 24 }
    var goldValue: Double { pureGold * goldPrice }
    var silverValue: Double { silver * silverPrice }
    var nisab: Double { bySilver ? Self.silverNisab * silverPrice : Self.goldNisab * goldPrice }
    var total: Double { max(0, cash + goldValue + silverValue + stocks + trade + owed - (minusDebts ? debts : 0)) }
    /// يحتاج سعر الذهب (أو الفضة) عشان نعرف النصاب
    var ready: Bool { nisab > 0 && (pureGold == 0 || goldPrice > 0) && (silver == 0 || silverPrice > 0) }
    var reached: Bool { ready && total >= nisab }
    var due: Double { reached ? (total * Self.rate * 100).rounded() / 100 : 0 }
}
