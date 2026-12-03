//
//  Level2Site.swift
//  Photo Club Hub HTML
//
//  Created by Peter van den Hamer on 07/09/2024.
//

import Ignite // for Site
import CoreData // for NSManagedObjectContext
import Photo_Club_Hub_Data // for Organization, Language

/// Ignite `Site` that generates a series of `Members` pages: one per (club × language) combination.
///
/// All pages are precomputed inside `init` (called within `bgContext.performAndWait`) so that all CoreData
/// reads happen on the correct queue before Ignite renders on its own cooperative queue.
struct Level2Pages: Site {

    let name: String = "Club members" // not too important: used in RSS and social media platforms
    let url: URL // The base URL for the site
    let builtInIconsEnabled: BootstrapOptions = .none // no Bootstrap icons used; expertise markers are emoji
    let author = "Peter van den Hamer"
    let homePage: TempRootPage // temporary placeholder; homePage always writes to Build/index.html
    let theme = MyTheme()

    let pages: [any StaticPage] // precomputed to avoid Core Data queries on wrong thread

    /// init() generates one `ExpertisePage` per (club × language), providing:
    ///  - that `language` has at least one `LocalizedExpertise`
    ///  - that `club` has at least one `MemberPortfolio` record
    ///
    /// If there are no clubs or no languages found, the debug mode app stops with a fatalError.
    ///
    /// - Parameters:
    ///   - moc: A `NSManagedObjectContext` whose queue this initializer must be called on.
    ///   - preferences: User settings; fields control display options and url of target host.
    init(moc: NSManagedObjectContext, preferences: PreferencesStructHTML) {
        url = preferences.selectedHost.baseURL // e.g. "http://localhost:8000" or "https://www.fcdegender.nl"

        // inject a function defining where the RootPage language links navigate to
        self.homePage = TempRootPage(relativePath: { languageID in
            OrganizationsPage.relativePath(languageID: languageID) })

        let clubType: String = OrganizationTypeEnum.club.rawValue // constant
        let clubsFetch: NSFetchRequest<Organization> = Organization.fetchRequest()
        // The fetch `.predicate` filters out non-club (now: Museum) organizations.
        // These would also be filtered out below when we generate pages for only Organizations
        // with at least one Member because Museums are not allowed to have Members.
        // But it is included here for clarity, safety (e.g. if new OrganizationTypes are added), and performance.
        // Which of these clubs get a page, status included, is left to `Members.hasMembersPage` below (HTML#279).
        // Every link to a members page asks the same function, so no link points at a page that isn't generated.
        clubsFetch.predicate = NSPredicate(format: "organizationType_.organizationTypeName_ = %@",
                                           argumentArray: [clubType])
        clubsFetch.sortDescriptors = [NSSortDescriptor(key: "nickName_", ascending: true)] // determinism only
        let clubs = (try? moc.fetch(clubsFetch)) ?? []

        // The Data package knows which languages the project supports, so the generated pages and the
        // geocoder always work with the same set (Data#57). Sorted by ISO code, just to be deterministic.
        let languages = Photo_Club_Hub_Data.Language.supportedLanguages(context: moc)
        print("Generating Level 2 pages for languages: \(languages.map(\.isoCode))")

        var pageList: [any StaticPage] = [] // we build the output here
        for language in languages {
            if language.isoCode != language.isoCode.lowercased() {
                ifDebugFatalError("Bad isoCode (not lowercase): \(language.isoCode)")
            }

            for club in clubs {
                // skip generating pages for clubs if page would show zero members
                guard Members.hasMembersPage(club: club, showFormerMembers: preferences.showFormerMembers) else {
                    continue
                }
                pageList.append(Members(moc: moc,
                                        club: club,
                                        pageLanguageID: language.isoCode,
                                        preferences: preferences))
            }
        } // outer loop for languages

        if pageList.isEmpty { ifDebugFatalError("No clubs or languages found in Level2Site.init()") }
        pages = pageList
    }

}
