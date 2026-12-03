//
//  ExpertisePage.swift
//  Photo Club Hub HTML
//
//  Created by Peter van den Hamer on 18/05/2026.
//

import Ignite // for StaticPage (note: this imports Ignite.Language which is not Photo_Club_Hub_Data.Language)
import CoreData // for NSManagedObjectContext
import Photo_Club_Hub_Data // for Expertise, Photographer, MemberPortfolio

/// An Ignite `StaticPage` that renders a single expertise tag's page in a single language.
/// Don't confuse it with `ExpertisesPage` which summarizes all available expertises.
///
/// Each page lists all photographers who have been tagged with a specific expertise (e.g. "Architecture"),
/// grouped by photographer. For each photographer, a row of clickable thumbnail images is shown —
/// one per club membership — each linking to the photographer's portfolio.
///
/// One `ExpertisePage` is generated per (expertise, language) combination by `Level0Site`.
/// The page path is derived from `ExpertisesPage.relativePath(languageID:expertiseID:)`.
struct ExpertisePage: StaticPage {
    var title: String { pageSnapshot.localizedName } // page title shown in browser tab

    let expertiseID: String // canonical (=English) ID, e.g. "Architecture"
    let pageLanguageID: String  // ISO 639-1 code, e.g. "nl"

    // example for path value: "/en/expertises/Architecture" or "/nl/expertises/Architecture" - not "../Archtectuur"
    var path: String { "/\(ExpertisesPage.relativePath(languageID: pageLanguageID, expertiseID: expertiseID))" }
    // description populates the meta-tag called "name" in the HTML header
    var description: String { "List of photographers with \(pageSnapshot.localizedName) expertise" }

    /// Everything needed to draw one thumbnail cell: one club membership of one photographer.
    /// Plain values only, so the cell can be rendered without touching Core Data.
    private struct MembershipCell {
        let roleDescriptionOfClubTown: String // e.g. "Member of Fotoclub Klik, Eindhoven"
        let portfolioURL: URL? // links to portfolio on clubs own site
        /// Path to the club's members page, e.g. "/nl/clubs/fgDeGender", or nil when that page isn't generated.
        /// `Members.hasMembersPage` decides. It says no when the club is inactive or possibly inactive, or when it is
        /// active but every membership is a former one and the preference to show former members is off.
        let clubPagePath: String?
        let thumbnailSrc: String // either "/images/foo.jpg" (local) or "https://..." (remote)
    }

    /// Everything needed to draw one photographer's card: a name line followed by a strip of membership cells.
    private struct PhotographerRow {
        let name: String // name of photographer
        let isDeceased: Bool // still reachable?
        let membershipCells: [MembershipCell] // clubs that the photographer is or was associated with
    }

    /// The complete content of the page, read from Core Data once in `init` and held as plain values.
    /// `body(context:)` reads only this, so rendering never touches managed objects or their context.
    private struct PageSnapshot {
        let localizedName: String // of Expertise tag
        let localizedUsage: String? // when to use Expertise tag
        let hasLocalizedExpertise: Bool // `temporary` expertises don't have translations
        let photographerRows: [PhotographerRow] // list of photographers with this expertise
    }

    private let pageSnapshot: PageSnapshot // filled during init()

    // MARK: - init()

    /// Creates the page for one expertise in one language, reading all its content from Core Data immediately.
    /// - Parameters:
    ///   - expertiseID: canonical (English) ID of the expertise, e.g. "Architecture".
    ///   - pageLanguageID: ISO 639-1 code of the page's language, e.g. "nl".
    ///   - moc: the context the snapshot is read from. Not retained by the page.
    ///   - preferences: decides between local and remote thumbnails, and whether former members count when
    ///     deciding if a club has a members page to link to.
    init(expertiseID: String, pageLanguageID: String,
         moc: NSManagedObjectContext,
         preferences: PreferencesStructHTML) {
        self.pageLanguageID = pageLanguageID
        self.expertiseID = expertiseID
        // fill snapshot now to avoid accessing @MainActor-isolated `preferences` on a background thread
        self.pageSnapshot = Self.makePageSnapshot(expertiseID: expertiseID, pageLanguageID: pageLanguageID,
                                                  moc: moc,
                                                  useLocalThumbnails: preferences.useLocalThumbnails,
                                                  showFormerMembers: preferences.showFormerMembers)
    }

    /// Reads the expertise's localized name and usage, and builds one `PhotographerRow` per listed photographer.
    ///
    /// Photographers come from `PhotographerExpertise.inScopeFetchRequest(expertiseID:)` and are sorted by first name.
    /// Each photographer's memberships of clubs that are not rejected are sorted by club name and town.
    /// If the page language has no translation of the expertise, its ID doubles as its name.
    ///
    /// All Core Data reads happen inside `performAndWait`, so managed objects are touched only on the moc's queue.
    /// The returned plain-value snapshot is safe to use on any thread.
    private static func makePageSnapshot(expertiseID: String,
                                         pageLanguageID: String,
                                         moc: NSManagedObjectContext,
                                         useLocalThumbnails: Bool,
                                         showFormerMembers: Bool) -> PageSnapshot {
        moc.performAndWait {
            let expertise = Expertise.find(context: moc, expertiseIdString: expertiseID)
            let localizedExpertise = expertise?.selectedLocalizedExpertise(isoCode: pageLanguageID).localizedExpertise

            let fetchRequest = PhotographerExpertise.inScopeFetchRequest(expertiseID: expertiseID)
            let photographerExpertises = (try? moc.fetch(fetchRequest)) ?? []

            let sortedPhotographers = photographerExpertises
                .map { $0.photographer }
                .sorted { $0.fullNameFirstLast < $1.fullNameFirstLast }

            // The page's language sets both the words and the club's town in each caption (Data#99).
            // Module name needed: Ignite also has a `Language`.
            let pageLanguage = Photo_Club_Hub_Data.Language.find(context: moc, isoCode: pageLanguageID)

            let rows: [PhotographerRow] = sortedPhotographers.map { photographer in // builds row per photographer
                // Memberships of inactive clubs are kept, as former memberships are. Those of rejected clubs are not.
                let sortedFilteredMemberships = photographer.memberships
                    .filter { $0.organization.status != .rejected }
                    .sorted { $0.organization.fullNameTown < $1.organization.fullNameTown }

                let membershipCells: [MembershipCell] = sortedFilteredMemberships.map { membership in
                    let thumbnailSrc: String
                    // A nil local name means the download failed, so fall back to the remote URL rather than
                    // point the page at a file that was never written (#265).
                    if useLocalThumbnails,
                       let localName = loadThumbnailToLocal(fullUrl: membership.featuredImageThumbnail) {
                        thumbnailSrc = "/images/" + localName
                    } else {
                        thumbnailSrc = membership.featuredImageThumbnail.absoluteString
                    }
                    // Level2Pages asks the same function, so the caption never links to a page that isn't generated.
                    let club = membership.organization
                    let hasClubPage = Members.hasMembersPage(club: club, showFormerMembers: showFormerMembers)
                    return MembershipCell(
                        roleDescriptionOfClubTown: membership.roleDescriptionOfClubTown(language: pageLanguage),
                        portfolioURL: membership.level3URL_,
                        clubPagePath: hasClubPage ? "/" + Members.relativePath(languageID: pageLanguageID,
                                                                               clubNickname: club.nickName) : nil,
                        thumbnailSrc: thumbnailSrc
                    )
                }

                return PhotographerRow(
                    name: photographer.fullNameFirstLast,
                    isDeceased: photographer.isDeceased,
                    membershipCells: membershipCells
                )
            }

            return PageSnapshot(localizedName: localizedExpertise?.name ?? expertiseID,
                                localizedUsage: localizedExpertise?.usage,
                                hasLocalizedExpertise: localizedExpertise != nil,
                                photographerRows: rows)
        }
    }

    // MARK: - Ignite body()

    /// Called by Ignite when publishing. Renders, top to bottom: the navigation bar, a heading with the expertise
    /// name and photographer count, the expertise's usage description, one card per photographer, and the footer.
    func body(context: PublishingContext) -> [BlockElement] {

        // MARK: - NavBar at bottom of screen

        SiteNavigationBar(pageLanguageID: pageLanguageID)

        // page title (showing which Expertise this page is about)
        // The narrow no-break space (\u{202F}) and the multiplication sign (×) stay literal here rather than in
        // `let`s as in makeExpertisesTable: interpolating them would turn them into %@ arguments of the
        // localization key, and the translations in PhotoClubHubHTML.Ignite.xcstrings could no longer match it.
        let count: Int = pageSnapshot.photographerRows.count
        Text(String(localized: "\(pageSnapshot.localizedName) expertise (\(count)\u{202F}×)",
                    table: "PhotoClubHubHTML.Ignite",
                    bundle: Bundle.forLanguage(pageLanguageID),
                    comment: "Heading at top of ExpertisePage showing expertise name and photographer count"))
            .font(.title1)
            .horizontalAlignment(.center)
            .margin(.top, .extraLarge)

        // sub-title (showing description of how the Expertise is supposed to be interpreted)
        expertiseDescriptionText()

        for row in pageSnapshot.photographerRows { // generate row-by-row
            photographerRow(for: row)
        }

        // info about when the page was generated
        FooterText(pageLanguageID: pageLanguageID)
    }

    // MARK: - Row and cell views

    /// The centered line under the heading that explains when the expertise tag applies.
    /// A supported expertise shows its usage text in the page language, or a warning if that text is missing.
    /// An unsupported expertise has no translations at all, so the page says so, naming it by its ID.
    private func expertiseDescriptionText() -> Text {
        if pageSnapshot.hasLocalizedExpertise {
            if let usage = pageSnapshot.localizedUsage {
                return Text(usage)
                    .horizontalAlignment(.center)
            } else {
                return Text(String(localized: "Missing usage description for \(pageSnapshot.localizedName)",
                                   table: "PhotoClubHubHTML.Ignite",
                                   bundle: Bundle.forLanguage(pageLanguageID),
                                   comment: "Missing usage warning near top op ExpertisePage"))
                    .horizontalAlignment(.center)
            }
        } else {
             return Text(String(
                        localized: "There is no description for \(expertiseID) because it is an unsupported expertise.",
                        table: "PhotoClubHubHTML.Ignite",
                        bundle: Bundle.forLanguage(pageLanguageID),
                        comment: "Missing usage description for an expertise"))
                .horizontalAlignment(.center)
        }
    }

    /// One photographer's card: the name (with a "deceased" badge where applicable) above a horizontal strip
    /// of membership cells. The strip scrolls sideways when a photographer has more cells than fit the width.
    private func photographerRow(for row: PhotographerRow) -> Group {
        Group {
            Text {
                Span(row.name)
                if row.isDeceased {
                    Badge(MemberStatus.deceased.displayNameForHTML(
                        languageBundle: Bundle.photoClubHubDataModuleForLanguage(pageLanguageID)
                    ))
                        .badgeStyle(.default)
                        .role(.secondary)
                        .margin(.leading, 10)
                }
            }
            .font(.title5)
            .margin(.top, .medium)
            .margin(.bottom, .small)

            Group {
                for cell in row.membershipCells {
                    membershipCell(for: cell)
                }
            }
            .style("display: flex", "flex-direction: row", "overflow-x: auto", "gap: 12px", "padding-bottom: 8px")
        }
        .padding()
        .background(Color(hex: "#F8F9FA")) // Bootstrap gray-100 aka near-white
        .cornerRadius(8)
        .style("border: 1px solid #DEE2E6") // Bootstrap gray-300 standard border color
        .margin(.bottom, .medium)
    }

    /// One fixed-width cell: a square thumbnail that opens the portfolio, above a caption naming role, club and town.
    ///
    /// The caption links to the club's members page only when that page is generated (`clubPagePath` non-nil).
    /// A membership without a portfolio URL links to the shared empty-portfolio page instead.
    /// `cellWidth` adds padding and border to the thumbnail width because Bootstrap sizes boxes as border-box:
    /// the CSS width includes both, so this keeps the thumbnail itself at `thumbnailWidth`.
    /// `flex-shrink: 0` stops the strip from squeezing cells, so it scrolls instead.
    private func membershipCell(for cell: MembershipCell) -> Group {
        let thumbnailWidth = 175
        let cellPadding = 8
        let cellBorderWidth = 1
        let cellWidth = thumbnailWidth + 2 * cellPadding + 2 * cellBorderWidth
        return Group {
            Image(cell.thumbnailSrc, description: "portfolio thumbnail")
                .lazy() // remote thumbnails must not block page load
                .resizable()
                .aspectRatio(.square, contentMode: .fill)
                .cornerRadius(8)
                .frame(width: thumbnailWidth)
                .cursor(.pointer)
                .onClick { // image links to portfolio
                    let safePortfolio = cell.portfolioURL
                        ?? URL(string: MemberPortfolio.emptyPortfolioURL)
                        ?? URL(string: "https://www.google.com")!
                    CustomAction("window.location.href=\"\(safePortfolio)\";")
                }

            let captionText = Text(cell.roleDescriptionOfClubTown)
                .font(.body)
                .horizontalAlignment(.center)
                .margin(0)
                .padding(0)
            if let clubPagePath = cell.clubPagePath { // caption links to club page
                captionText
                    .cursor(.pointer)
                    .onClick {
                        CustomAction("window.location.href=\"\(clubPagePath)\";")
                    }
            } else {
                captionText
            }
        }
        .style("width: \(cellWidth)px", "text-align: center", "flex-shrink: 0",
               "background-color: #FFFFFF", "border-radius: 6px", "padding: \(cellPadding)px",
               "border: \(cellBorderWidth)px solid #DEE2E6")
    }
}

extension PhotographerExpertise { // will move to Package (Data#124)

    /// Fetches the photographers listed on the page of an expertise: those with at least one membership of a club that
    /// is in scope, meaning any status except rejected, as in `Organization.inScopePredicate` (HTML#279).
    /// `ExpertisesPage` counts with the same request, so its counts match these pages.
    static func inScopeFetchRequest(expertiseID: String) -> NSFetchRequest<PhotographerExpertise> {
        let request: NSFetchRequest<PhotographerExpertise> = PhotographerExpertise.fetchRequest()
        // ANY tests each membership separately: a photographer who is also in a rejected club is still listed.
        request.predicate = NSPredicate(
            format: "expertise_.id_ = %@ AND ANY photographer_.memberships_.organization_.status_ != %@",
            argumentArray: [expertiseID, OrganizationStatus.rejected.rawValue])
        return request
    }

}
