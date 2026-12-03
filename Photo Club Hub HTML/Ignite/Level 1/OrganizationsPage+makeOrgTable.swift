//
//  OrganizationsPage+makeOrgTable.swift
//  Photo Club Hub HTML
//
//  Created by Peter van den Hamer on 15/02/2025.
//

import Foundation // for Locale and String.compare(_:locale:)
import Ignite // for Table
import CoreData // for NSSortDescriptor
import Photo_Club_Hub_Data // for Organization

struct MakeClubsTableResult {
    let table: Table // Table is an Ignite Table
    let organizationsCount: Int // count of clubs or museums
}

extension OrganizationsPage {

    // swiftlint:disable function_body_length

    /// Builds organizations tables from the records in Core Data.
    ///
    /// Fetches the active `Organization`s of `organizationType` (HTML#279), and returns an Ignite `Table`
    /// plus the number of organizations in it.
    /// Inactive, possibly inactive and rejected ones get no row and are not counted.
    ///
    /// A club's name and member count link to its members page only when `Members.hasMembersPage` says it has one.
    ///
    /// Country and Town columns show geocoded localized names using the `LocalizedAddress` table,
    /// falling back to the JSON-provided town when a language or its `LocalizedAddress` row is missing.
    /// Rows are sorted in-memory by localized Country → Town → Name using the page's locale.
    ///
    /// Members and Fotobond# columns are irrelevant and thus suppressed for Museums.
    /// The distinction between current and former Members is also irrelevant for Museums
    /// (because there are no members).
    ///
    /// - Parameters:
    ///   - moc: The Core Data managed object context used for fetching.
    ///   - organizationType: Which kind of organization the table lists, clubs or museums.
    ///   - pageLanguageID: ISO 639-1 language code used for localization and internal link paths.
    /// - Returns: `MakeClubsTableResult` containing the rendered table and number of found Organizations.
    mutating func makeOrgTable(moc: NSManagedObjectContext,
                               organizationType: OrganizationTypeEnum,
                               pageLanguageID: String) -> MakeClubsTableResult {
        do {
            let fetchRequest: NSFetchRequest<Organization> = Organization.fetchRequest()

            // All organization types: unsorted fetch -> sorted in-memory below by localCountry → localTown → Name

            // Only active organizations get a row, and thereby count (HTML#279).
            fetchRequest.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                NSPredicate(format: "organizationType_.organizationTypeName_ = %@",
                            argumentArray: [organizationType.rawValue]),
                Organization.activePredicate
            ])
            var organizations: [Organization] = try moc.fetch(fetchRequest)

            // Fetch Language entity for this page (used for LocalizedAddress lookup and sorting)
            let langRequest: NSFetchRequest<Photo_Club_Hub_Data.Language> =
                Photo_Club_Hub_Data.Language.fetchRequest()
            langRequest.predicate = NSPredicate(format: "isoCode_ = %@", pageLanguageID.lowercased())
            let pageLanguage: Photo_Club_Hub_Data.Language? = (try? moc.fetch(langRequest))?.first

            // Sort in-memory by localized Country → Town → Name using the page's locale.
            // Organizations without a LocalizedAddress (empty-string fallback) sort to the top.
            //
            // The keys below read `localizedCountry_` / `localizedTown_` directly rather than through
            // `Organization.localizedCountry(for:)`, which the displayed cells now use. That is deliberate:
            // the accessor answers "Country?" for a missing row, which would collate among the C's and
            // scatter the un-reverseGeocoded organizations through the table instead of grouping them where they
            // can be seen at a glance. Display string and sort key are different questions here.
            if let pageLanguage {
                let locale = Locale(identifier: pageLanguageID)
                organizations.sort { lhs, rhs in
                    let addrLhs = lhs.localizedAddress(for: pageLanguage)
                    let addrRhs = rhs.localizedAddress(for: pageLanguage)

                    let countryLhs = addrLhs?.localizedCountry_ ?? ""
                    let countryRhs = addrRhs?.localizedCountry_ ?? ""
                    let countryOrder = countryLhs.compare(countryRhs, locale: locale)
                    if countryOrder != .orderedSame { // decided based on localized Country string
                        return countryOrder == .orderedAscending
                    }

                    let townLhs = addrLhs?.localizedTown_ ?? ""
                    let townRhs = addrRhs?.localizedTown_ ?? ""
                    let townOrder = townLhs.compare(townRhs, locale: locale)
                    if townOrder != .orderedSame { // decided based on localized Town string
                        return townOrder == .orderedAscending
                    }

                    return lhs.fullName.compare(rhs.fullName, locale: locale) == .orderedAscending
                }
            }

            return MakeClubsTableResult(
                table: Table {
                    for org in organizations {
                        makeClubRow(moc: moc, club: org, pageLanguage: pageLanguage, pageLanguageID: pageLanguageID)
                    }
                }
                header: {
                    String(localized: "Country",
                           table: "PhotoClubHubHTML.Ignite",
                           bundle: Bundle.forLanguage(pageLanguageID),
                           comment: "HTML table header for country column.")
                    String(localized: "Town",
                           table: "PhotoClubHubHTML.Ignite",
                           bundle: Bundle.forLanguage(pageLanguageID),
                           comment: "HTML table header for town column.")
                    if organizationType == .museum {
                        String(localized: "Museum name",
                               table: "PhotoClubHubHTML.Ignite",
                               bundle: Bundle.forLanguage(pageLanguageID),
                               comment: "HTML table header for museum name column.")
                    } else {
                        String(localized: "Club name",
                               table: "PhotoClubHubHTML.Ignite",
                               bundle: Bundle.forLanguage(pageLanguageID),
                               comment: "HTML table header for club name column.")
                    }
                    if organizationType == .club {
                        String(localized: "Members",
                               table: "PhotoClubHubHTML.Ignite",
                               bundle: Bundle.forLanguage(pageLanguageID),
                               comment: "HTML table header for member count column.")
                    }
                    if organizationType == .museum {
                        String(localized: "Museum website",
                               table: "PhotoClubHubHTML.Ignite",
                               bundle: Bundle.forLanguage(pageLanguageID),
                               comment: "HTML table header for museum website link.")
                    } else {
                        String(localized: "Club website",
                               table: "PhotoClubHubHTML.Ignite",
                               bundle: Bundle.forLanguage(pageLanguageID),
                               comment: "HTML table header for clubs website link.")
                    }
                    if organizationType == .club {
                        String(localized: "Fotobond #",
                               table: "PhotoClubHubHTML.Ignite",
                               bundle: Bundle.forLanguage(pageLanguageID),
                               comment: "HTML table header for club's identifier in Fotobond.")
                    }
                    if organizationType == .club {
                        String(localized: "JSON",
                               table: "PhotoClubHubHTML.Ignite",
                               bundle: Bundle.forLanguage(pageLanguageID),
                               comment: "HTML table header for link to JSON input file.")
                    }
                },
                organizationsCount: organizations.count
            )
        } catch {
            fatalError("Failed to fetch organizations: \(error)")
        }

    }
    // swiftlint:enable function_body_length

    // generates single Ignite Row in an Ignite table
    // swiftlint:disable:next function_body_length
    private mutating func makeClubRow(moc: NSManagedObjectContext,
                                      club: Organization,
                                      pageLanguage: Photo_Club_Hub_Data.Language?,
                                      pageLanguageID: String) -> Row {

        return Row { // Ignite Row

            Column { // country
                // Compute displayCountry outside the Group{} builder to satisfy the result builder
                let displayCountry: String = {
                    guard let pageLanguage else { return "" } // no Language row for this page's language
                    return club.localizedCountry(for: pageLanguage) // "Country?" until the pair is geocoded
                }()
                Group {
                    Span(displayCountry)
                } .horizontalAlignment(.leading) .padding(.none) .margin(0)
            } .verticalAlignment(.middle)

            Column { // town
                // Compute displayTown outside the Group{} builder to satisfy the result builder
                let displayTown: String = {
                    // The row is only tested for existence: diacritics are stripped from the JSON-supplied
                    // fallback but deliberately kept on a geocoded name, so the two branches stay apart.
                    guard let pageLanguage, club.localizedAddress(for: pageLanguage) != nil
                    else { return String("\(club.town)".replacingUTF8Diacritics) }
                    return club.localizedTown(for: pageLanguage)
                }()
                Group {
                    Span(displayTown)
                } .horizontalAlignment(.leading) .padding(.none) .margin(0)
            } .verticalAlignment(.middle)

            Column { // club/museum name
                let hasMembersPage = Members.hasMembersPage(club: club, showFormerMembers: showFormerMembers)
                let membershipListPath: String? = (organizationType == .club && hasMembersPage) ?
                    Members.relativePath(languageID: pageLanguageID, clubNickname: club.nickName) : nil
                Group {
                    if let membershipListPath {
                        Text {
                            Link(String(club.fullName.replacingUTF8Diacritics),
                                 target: "/\(membershipListPath)"
                            )
                            .linkStyle(.hover)
                        } .font(.title5) .padding(.none) .margin(0)
                    } else {
                        club.fullName.replacingUTF8Diacritics
                    }
                } .horizontalAlignment(.leading) .padding(.none) .margin(0)
            } .verticalAlignment(.middle)

            if organizationType == .club {
                Column { // member count for this club
                    let membershipListPath = Members.relativePath(languageID: pageLanguageID,
                                                                  clubNickname: club.nickName)
                    if Members.hasMembersPage(club: club, showFormerMembers: showFormerMembers) {
                        Span(
                            Link(String("\(club.members.filter { !$0.isFormerMember }.count)"),
                                 target: "/\(membershipListPath)")
                                .linkStyle(.hover)
                        )
                    }
                } .verticalAlignment(.middle)
            }

            Column { // website
                if club.organizationWebsite != nil {
                    Text {
                        Link(String(localized: "🌐",
                                    table: "PhotoClubHubHTML.Ignite",
                                    comment: "Unicode globe symbol in cells in club website column"),
                             target: club.organizationWebsite!)
                        .linkStyle(.hover)
                    } .font(.title5) .padding(.none) .margin(0)
                }
            } .verticalAlignment(.middle)

            if organizationType == .club {
                Column { // Fotobond
                    if let fotobondClubNumber = club.fotobondClubNumber {
                        String(fotobondClubNumber.display) // Int16 301 is displayed as 0301, nil is displayed as "-"
                    } else {
                        String("-")
                    }
                }
                    .verticalAlignment(.middle)
                    .margin(.leading, 10)
            }

            if organizationType == .club {
                Column { // JSON
                    if !club.members.isEmpty {
                        let url: String =
                            "https://github.com/vdhamer/Photo-Club-Hub/blob/main/JSON/\(club.nickName).level2.json"
                        Link(String("json"), target: url)
                    }
                } .verticalAlignment(.middle)
            }

        }

    }

}
