import XCTest
@testable import MidgarOffersUI
@testable import aotd

@MainActor final class PaywallViewModelTests: XCTestCase {

    private var store: StubStore!
    private var scheduler: StubReminderScheduler!

    override func setUp() async throws {
        try await super.setUp()
        store = StubStore()
        scheduler = StubReminderScheduler()
    }

    override func tearDown() async throws {
        store = nil
        scheduler = nil
        try await super.tearDown()
    }

    private func makeSut(reason: PaywallReason = .generalUpgrade) -> PaywallViewModel {
        PaywallViewModel(reason: reason, store: store, reminderScheduler: scheduler)
    }

    private static let fullPlans = PremiumPlans(
        annual: PremiumPlanInfo(
            productId: .premiumAnnual,
            localizedPrice: "$39.99",
            price: 39.99,
            monthlyEquivalentPrice: "$3.33",
            trialDays: 7),
        monthly: PremiumPlanInfo(
            productId: .premiumMonthly,
            localizedPrice: "$9.99",
            price: 9.99,
            monthlyEquivalentPrice: nil,
            trialDays: nil),
        lifetime: PremiumPlanInfo(
            productId: .ultimateEnlightenment,
            localizedPrice: "$89.99",
            price: 89.99,
            monthlyEquivalentPrice: nil,
            trialDays: nil)
    )

    func testPlanCardsLeadWithLifetimeThenAnnualThenMonthly() {
        store.plans = Self.fullPlans
        let sut = makeSut()

        sut.loadProducts()

        XCTAssertEqual(sut.planCards.map(\.plan), [.lifetime, .annual, .monthly])
    }

    func testAnnualCardCarriesTrialBadgeAndMonthlyEquivalent() {
        store.plans = Self.fullPlans
        let sut = makeSut()

        sut.loadProducts()

        let annual = sut.planCards.first { $0.plan == .annual }
        XCTAssertEqual(annual?.badge, .freeTrial(days: 7))
        XCTAssertEqual(annual?.billedPrice, "$39.99/year")
        XCTAssertEqual(annual?.detail, "≈ $3.33/month, billed yearly")
    }

    func testLifetimeCardShowsOneTimeFraming() {
        store.plans = Self.fullPlans
        let sut = makeSut()

        sut.loadProducts()

        let lifetime = sut.planCards.first { $0.plan == .lifetime }
        XCTAssertEqual(lifetime?.badge, .ownForever)
        XCTAssertEqual(lifetime?.billedPrice, "$89.99 once")
    }

    func testDefaultSelectionIsLifetimeEvenBesideATrial() {
        store.plans = Self.fullPlans
        let sut = makeSut()

        sut.loadProducts()

        XCTAssertEqual(sut.selectedPlan, .lifetime)
        XCTAssertEqual(sut.ctaTitle, "Unlock Forever")
        XCTAssertFalse(sut.showsNoPaymentDueNow)
        XCTAssertNil(sut.timelineSteps)
        XCTAssertTrue(sut.disclosureText.contains("One-time payment of $89.99"))
        XCTAssertEqual(sut.assuranceSteps.map(\.title), ["Unlocks right away", "Yours for good", "On all your devices"])
    }

    func testBuyingWithoutChoosingBuysLifetime() {
        store.plans = Self.fullPlans
        store.purchaseResult = .success(.purchased)
        let sut = makeSut()
        sut.loadProducts()

        sut.purchaseSelectedPlan()

        XCTAssertEqual(store.purchasedProducts, [.ultimateEnlightenment])
        XCTAssertTrue(scheduler.scheduledTrialDays.isEmpty)
    }

    func testACampaignLowersItsPlanUnderItsOwnProductAndNoOtherPlanSaysWhatItSaves() {
        store.plans = Self.fullPlans
        store.purchaseResult = .success(.purchased)
        let campaign = MidgarPlanOffer(
            productID: "com.marcusziade.aotd.shelf.premium.night", insteadOf: ProductIdentifier.premiumMonthly.rawValue, price: 4.99,
            priceDisplay: "$4.99", regular: 9.99, regularDisplay: "$9.99", detail: "Until Sunday")
        var running: MidgarPlanOffer? = campaign
        let sut = PaywallViewModel(reason: .campaign, store: store, reminderScheduler: scheduler, campaign: { _ in running })
        sut.loadProducts()

        XCTAssertEqual(sut.selectedPlan, .monthly)
        XCTAssertEqual(sut.runningCampaign, campaign)
        XCTAssertNil(sut.annualSavingsPercent)
        let monthly = sut.planCards.first { $0.plan == .monthly }
        XCTAssertEqual(monthly?.billedPrice, "$4.99/month")
        XCTAssertEqual(monthly?.detail, "Until Sunday")
        XCTAssertEqual(monthly?.badge, .saved("Save 50%"))
        XCTAssertTrue(sut.disclosureText.contains("$4.99"))

        sut.purchaseSelectedPlan()
        XCTAssertEqual(store.purchasedProducts, [.premiumMonthly])
        XCTAssertEqual(store.soldProducts, [campaign.productID])

        running = nil
        sut.sellAtTodaysPrices()
        XCTAssertNil(sut.runningCampaign)
        XCTAssertEqual(sut.planCards.first { $0.plan == .monthly }?.billedPrice, "$9.99/month")
    }

    func testTrialIneligibleAnnualShowsSubscribeCTA() {
        store.plans = PremiumPlans(
            annual: PremiumPlanInfo(productId: .premiumAnnual, localizedPrice: "$39.99", price: 39.99, monthlyEquivalentPrice: nil, trialDays: nil),
            monthly: nil,
            lifetime: nil)
        let sut = makeSut()

        sut.loadProducts()

        XCTAssertEqual(sut.ctaTitle, "Unlock All 21 Paths")
        XCTAssertFalse(sut.showsNoPaymentDueNow)
        XCTAssertNil(sut.timelineSteps)
        XCTAssertEqual(sut.assuranceSteps.map(\.title), ["Unlocks right away", "Cancel anytime", "On all your devices"])
    }

    func testAnnualWithoutTrialCarriesItsSavingsAgainstMonthly() {
        store.plans = PremiumPlans(
            annual: PremiumPlanInfo(productId: .premiumAnnual, localizedPrice: "$39.99", price: 39.99, monthlyEquivalentPrice: "$3.33", trialDays: nil),
            monthly: PremiumPlanInfo(productId: .premiumMonthly, localizedPrice: "$9.99", price: 9.99, monthlyEquivalentPrice: nil, trialDays: nil),
            lifetime: nil)
        let sut = makeSut()

        sut.loadProducts()

        XCTAssertEqual(sut.annualSavingsPercent, 66)
        XCTAssertEqual(sut.planCards.first { $0.plan == .annual }?.badge, .savePercent(66))
    }

    func testAnnualPricedAboveTwelveMonthsCarriesNoSavings() {
        store.plans = PremiumPlans(
            annual: PremiumPlanInfo(productId: .premiumAnnual, localizedPrice: "$129.99", price: 129.99, monthlyEquivalentPrice: nil, trialDays: nil),
            monthly: PremiumPlanInfo(productId: .premiumMonthly, localizedPrice: "$9.99", price: 9.99, monthlyEquivalentPrice: nil, trialDays: nil),
            lifetime: nil)
        let sut = makeSut()

        sut.loadProducts()

        XCTAssertNil(sut.annualSavingsPercent)
        XCTAssertNil(sut.planCards.first { $0.plan == .annual }?.badge)
    }

    func testLessonFinishedNamesTheChosenPathAndOffersItAlone() {
        let sut = makeSut(reason: .lessonFinished(nextPath: (id: "norse", name: "Norse")))

        XCTAssertEqual(sut.reason.title, "Keep the Journey Going")
        XCTAssertTrue(sut.reason.subtitle().contains("Norse"))
        XCTAssertEqual(sut.aLaCarteProduct, .norse)
    }

    func testLessonFinishedWithoutAChoiceOffersNoSinglePath() {
        let sut = makeSut(reason: .lessonFinished(nextPath: nil))

        XCTAssertNil(sut.aLaCarteProduct)
        XCTAssertNil(sut.aLaCarteText)
    }

    func testSelectingTheTrialAnnualShowsTrialCTAAndBackToLifetimeHidesIt() {
        store.plans = Self.fullPlans
        let sut = makeSut()
        sut.loadProducts()

        var selectionChanges = 0
        sut.onSelectionChanged = { selectionChanges += 1 }
        sut.select(.annual)

        XCTAssertEqual(sut.ctaTitle, "Start My 7-Day Free Trial")
        XCTAssertTrue(sut.showsNoPaymentDueNow)

        sut.select(.lifetime)

        XCTAssertEqual(selectionChanges, 2)
        XCTAssertEqual(sut.ctaTitle, "Unlock Forever")
        XCTAssertFalse(sut.showsNoPaymentDueNow)
        XCTAssertNil(sut.timelineSteps)
    }

    func testTimelineStepsForSevenDayTrial() {
        store.plans = Self.fullPlans
        let sut = makeSut()
        sut.loadProducts()
        sut.select(.annual)

        let steps = sut.timelineSteps
        XCTAssertEqual(steps?.count, 3)
        XCTAssertEqual(steps?[0].title, "Today")
        XCTAssertEqual(steps?[1].title, "Day 5")
        XCTAssertEqual(steps?[2].title, "Day 7")
        XCTAssertTrue(steps?[2].detail.contains("$39.99/year") == true)
    }

    func testAnnualDisclosureStatesTrialPriceAndAutoRenewal() {
        store.plans = Self.fullPlans
        let sut = makeSut()
        sut.loadProducts()
        sut.select(.annual)

        XCTAssertTrue(sut.disclosureText.contains("7 days free"))
        XCTAssertTrue(sut.disclosureText.contains("$39.99 per year"))
        XCTAssertTrue(sut.disclosureText.contains("Auto-renews"))
    }

    func testSelectionFallsBackToFirstAvailablePlanWhenLifetimeMissing() {
        store.plans = PremiumPlans(
            annual: PremiumPlanInfo(productId: .premiumAnnual, localizedPrice: "$39.99", price: 39.99, monthlyEquivalentPrice: nil, trialDays: nil),
            monthly: PremiumPlanInfo(productId: .premiumMonthly, localizedPrice: "$9.99", price: 9.99, monthlyEquivalentPrice: nil, trialDays: nil),
            lifetime: nil)
        let sut = makeSut()

        sut.loadProducts()

        XCTAssertEqual(sut.selectedPlan, .annual)
        XCTAssertEqual(sut.ctaTitle, "Unlock All 21 Paths")
    }

    func testALaCarteProductForLockedPath() {
        let sut = makeSut(reason: .lockedPath(beliefSystemId: "norse"))

        XCTAssertEqual(sut.aLaCarteProduct, .norse)
    }

    func testALaCarteProductForOracleLimitMapsDeityPack() {
        let sut = makeSut(reason: .oracleLimit(deityId: "anubis", deityName: "Anubis"))

        XCTAssertEqual(sut.aLaCarteProduct, .egyptianPantheon)
    }

    func testNoALaCarteProductForGeneralUpgrade() {
        XCTAssertNil(makeSut(reason: .generalUpgrade).aLaCarteProduct)
    }

    func testOracleLimitAlsoOffersTheOracleWisdomPackAndBuysIt() {
        store.purchaseResult = .success(.purchased)
        let sut = makeSut(reason: .oracleLimit(deityId: "anubis", deityName: "Anubis"))

        XCTAssertEqual(sut.oracleWisdomProduct, .oracleWisdom)
        XCTAssertNotNil(sut.oracleWisdomText)
        sut.purchaseOracleWisdom()

        XCTAssertEqual(store.purchasedProducts, [.oracleWisdom])
    }

    func testOnlyTheOracleLimitOffersTheOracleWisdomPack() {
        for reason: PaywallReason in [.generalUpgrade, .lockedPath(beliefSystemId: "norse"), .premiumWeekEnded] {
            XCTAssertNil(makeSut(reason: reason).oracleWisdomText)
        }
    }

    func testPurchasingTrialAnnualSchedulesReminder() {
        store.plans = Self.fullPlans
        store.purchaseResult = .success(.purchased)
        let sut = makeSut()
        sut.loadProducts()
        sut.select(.annual)

        var states: [PaywallViewModel.PurchaseState] = []
        sut.onPurchaseStateChanged = { states.append($0) }
        sut.purchaseSelectedPlan()

        XCTAssertEqual(store.purchasedProducts, [.premiumAnnual])
        XCTAssertEqual(scheduler.scheduledTrialDays, [7])
        guard case .purchasing = states.first, case .success = states.last else {
            return XCTFail("Expected purchasing then success, got \(states)")
        }
    }

    func testPurchasingMonthlyDoesNotScheduleReminder() {
        store.plans = Self.fullPlans
        store.purchaseResult = .success(.purchased)
        let sut = makeSut()
        sut.loadProducts()

        sut.select(.monthly)
        sut.purchaseSelectedPlan()

        XCTAssertEqual(store.purchasedProducts, [.premiumMonthly])
        XCTAssertTrue(scheduler.scheduledTrialDays.isEmpty)
    }

    func testFailedPurchaseReportsFailureAndSkipsReminder() {
        store.plans = Self.fullPlans
        store.purchaseResult = .failure(NSError(domain: "test", code: 1))
        let sut = makeSut()
        sut.loadProducts()

        var states: [PaywallViewModel.PurchaseState] = []
        sut.onPurchaseStateChanged = { states.append($0) }
        sut.purchaseSelectedPlan()

        guard case .failure = states.last else {
            return XCTFail("Expected failure state, got \(states)")
        }
        XCTAssertTrue(scheduler.scheduledTrialDays.isEmpty)
    }

    func testAskToBuyReportsPendingAndSkipsReminder() {
        store.plans = Self.fullPlans
        store.purchaseResult = .success(.pending)
        let sut = makeSut()
        sut.loadProducts()

        var states: [PaywallViewModel.PurchaseState] = []
        sut.onPurchaseStateChanged = { states.append($0) }
        sut.purchaseSelectedPlan()

        guard case .pending = states.last else {
            return XCTFail("Expected pending state, got \(states)")
        }
        XCTAssertTrue(scheduler.scheduledTrialDays.isEmpty)
    }

    func testCancelledPurchaseReportsCancelledAndSkipsReminder() {
        store.plans = Self.fullPlans
        store.purchaseResult = .success(.cancelled)
        let sut = makeSut()
        sut.loadProducts()

        var states: [PaywallViewModel.PurchaseState] = []
        sut.onPurchaseStateChanged = { states.append($0) }
        sut.purchaseSelectedPlan()

        guard case .cancelled = states.last else {
            return XCTFail("Expected cancelled state, got \(states)")
        }
        XCTAssertTrue(scheduler.scheduledTrialDays.isEmpty)
    }

    func testPurchaseALaCarteBuysContextProduct() {
        store.purchaseResult = .success(.purchased)
        let sut = makeSut(reason: .lockedPath(beliefSystemId: "wicca"))

        sut.purchaseALaCarte()

        XCTAssertEqual(store.purchasedProducts, [.wicca])
        XCTAssertTrue(scheduler.scheduledTrialDays.isEmpty)
    }
}

private final class StubStore: PaywallProductProviding {

    var plans: PremiumPlans = .empty
    var purchaseResult: Result<PurchaseOutcome, Error> = .success(.purchased)
    var prices: [ProductIdentifier: String] = [:]
    private(set) var purchasedProducts: [ProductIdentifier] = []
    private(set) var soldProducts: [String] = []

    func fetchPremiumPlans(completion: @escaping (PremiumPlans) -> Void) {
        completion(plans)
    }

    func formattedPrice(for productId: ProductIdentifier) -> String? {
        prices[productId]
    }

    func fetchAndCachePrice(for productId: ProductIdentifier, completion: @escaping (String?) -> Void) {
        completion(prices[productId])
    }

    func purchase(productId: ProductIdentifier, soldAs: String, completion: @escaping (Result<PurchaseOutcome, Error>) -> Void) {
        purchasedProducts.append(productId)
        soldProducts.append(soldAs)
        completion(purchaseResult)
    }

    func restorePurchases(completion: @escaping (Result<Bool, Error>) -> Void) {
        completion(.success(true))
    }
}

private final class StubReminderScheduler: TrialReminderScheduling {

    private(set) var scheduledTrialDays: [Int] = []

    func scheduleTrialEndingReminder(trialDays: Int) {
        scheduledTrialDays.append(trialDays)
    }
}
