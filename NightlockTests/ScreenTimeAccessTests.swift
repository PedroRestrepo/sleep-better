import FamilyControls
import Testing

@testable import Nightlock

/// No welcome-screen flash on launch (D42).
@Suite("Screen Time access")
struct ScreenTimeAccessTests {
    @Test func approvedShowsTheApp() {
        #expect(ScreenTimeAccess.showsApp(.approved, wasApproved: false, settled: false))
    }

    @Test func stillLoadingAtLaunchTrustsTheLastApproval() {
        #expect(ScreenTimeAccess.showsApp(.notDetermined, wasApproved: true, settled: false))
    }

    @Test func newUsersSeeTheWelcomeScreen() {
        #expect(!ScreenTimeAccess.showsApp(.notDetermined, wasApproved: false, settled: false))
    }

    @Test func revokedAccessBringsTheWelcomeBack() {
        #expect(!ScreenTimeAccess.showsApp(.denied, wasApproved: true, settled: false))
        #expect(!ScreenTimeAccess.showsApp(.notDetermined, wasApproved: true, settled: true))
    }
}
