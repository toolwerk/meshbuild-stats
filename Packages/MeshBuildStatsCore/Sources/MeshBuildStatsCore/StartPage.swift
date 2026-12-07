/// Einstellung „Startseite“ (SPEC §4, §7): mit welcher Seite die Übersicht aufgeht.
public enum StartPage: String, CaseIterable, Sendable {
    case automatic, jobs, hosts, history

    /// Die zu öffnende Seite, nie `.automatic`.
    public func resolve(hasOwnJobs: Bool) -> StartPage {
        switch self {
        case .automatic: hasOwnJobs ? .jobs : .hosts
        case .jobs, .hosts, .history: self
        }
    }
}
