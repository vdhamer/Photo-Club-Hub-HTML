//
//  Members.swift
//  Photo Club Hub HTML
//
//  Created by Peter van den Hamer on 06/09/2024.
//

import Ignite // for StaticPage
import CoreData // for ManagedObjectContext
import SwiftImageReadWrite // for image format conversion
import Photo_Club_Hub_Data // for Organization

struct Members: StaticPage {
    var title: String {
        String(localized: "Members",
               table: "PhotoClubHubHTML.Ignite",
               bundle: pageLanguageBundle,
               comment: "HTML page title (shown in browser tab) for the Members page")
    }

    let pageLanguageID: String  // ISO 639-1 code, e.g. "nl"
    let clubNickname: String // used to build the page path, e.g. "fgWaalre"
    let pageLanguageBundle: Bundle // derived from pageLanguageID; internal so extensions in this module can access it

    static func relativePath(languageID: String, clubNickname: String) -> String {
        "\(languageID)/clubs/\(clubNickname)" // should match Photo Club Hub HTML/Documentation/Folders.md
    }
    var path: String { "/\(Self.relativePath(languageID: pageLanguageID, clubNickname: clubNickname))" }

    private var currentMembers = Table {} // initialite to empty table, then fill during init()
    private var formerMembers = Table {} // same story
    var currentMembersTotalYears: Double = 0 // updated in memberRow()
    var formerMembersTotalYears: Double = 0 // updated in memberRow()
    private var currentMembersCount: Int = 0 // updated in makeTable(), Table doesn't support Table.count
    private var currentMembersCountWithStartDate: Int = 0
    private var formerMembersCount: Int = 0 // updated in makeTable(), Table doesn't support Table.count
    private var formerMembersCountWithStartDate: Int = 0

    // Membership dates hold a calendar day as midnight GMT, so the generated site doesn't depend on
    // the time zone of the Mac that generates it. "2020-01-01" would otherwise print as 2019 west of GMT.
    let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = .gmt
        return formatter
    }()

    // Neither the context nor the Organization is stored. This page is handed to Ignite's async `publish()`,
    // and both are non-`Sendable`, so they stay `init` parameters and what `body()` needs from the club is
    // copied out as a String while the context's queue still owns it (#255).
    private var clubFullNameTown: String

    // MARK: - init()

    init(moc: NSManagedObjectContext, club: Organization, pageLanguageID: String, preferences: PreferencesStructHTML) {
        self.clubFullNameTown = club.fullNameTown
        self.pageLanguageID = pageLanguageID
        self.clubNickname = club.nickName
        self.pageLanguageBundle = Bundle.forLanguage(pageLanguageID)

        let makeTableResult = makeMembersTable(former: false, moc: moc, club: club, preferences: preferences)
        currentMembersCount = makeTableResult.memberCount
        currentMembers = makeTableResult.table
        currentMembersCountWithStartDate = makeTableResult.memberCountWithStartDate
        if preferences.showFormerMembers {
            let makeTableResult = makeMembersTable(former: true, moc: moc, club: club, preferences: preferences)
            formerMembersCount = makeTableResult.memberCount
            formerMembersCountWithStartDate = makeTableResult.memberCountWithStartDate
            formerMembers = makeTableResult.table
        }
    }

    // MARK: - body()

    // swiftlint:disable:next function_body_length
    func body(context: PublishingContext) -> [BlockElement] {

        // MARK: - Links

        SiteNavigationBar(pageLanguageID: pageLanguageID)

        // MARK: - current members

        Text {
            Badge(String(localized: "Current members of \(clubFullNameTown)",
                         table: "PhotoClubHubHTML.Ignite",
                         bundle: pageLanguageBundle,
                         comment: "Title badge at top of Members HTML page"))
                .badgeStyle(.subtleBordered)
                .role(.success)
        }
        .font(.title2) .horizontalAlignment(.center) .margin([.top, .bottom], .large)

        currentMembers // this is an Ignite Table that renders an array of Ignite Rows
            .tableStyle(.stripedRows)
            .tableBorder(true)
            .horizontalAlignment(.center)

        if currentMembersTotalYears > 0 && currentMembersCountWithStartDate > 0 {
            Alert {
                Text {String(localized:
                             """
                             Average membership duration for these \(currentMembersCount) club members is \
                             \(formatYears(currentMembersTotalYears/Double(currentMembersCountWithStartDate))) \
                             years.
                             """,
                             table: "PhotoClubHubHTML.Ignite",
                             bundle: pageLanguageBundle,
                             comment: "Table footnote showing average years of membership of all members."
                )} .horizontalAlignment(.center)
            }
            .margin(.top, .small)
        } else {
            Alert {
                Text { "" }
            }
            .margin(.top, .small)
        }

        Divider() // would like it in a darker color

        // MARK: - former members

        if formerMembersCount > 0 {
            Text {
                Badge(String(localized: "\(formerMembersCount) former members",
                             table: "PhotoClubHubHTML.Ignite",
                             bundle: pageLanguageBundle,
                             comment: "Number of former members"))
                .badgeStyle(.subtleBordered)
                .role(.secondary)
            }
            .font(.title2) .horizontalAlignment(.center) .margin([.top, .bottom], .large)

            formerMembers
                .tableStyle(.stripedRows)
                .tableBorder(true)
                .horizontalAlignment(.center)

            if formerMembersTotalYears > 0 && formerMembersCount > 0 {
                Alert {
                    Text { String(localized:
                                  """
                                  The listed ex-members were members of this club for, on average, \
                                  \(formatYears(formerMembersTotalYears/Double(formerMembersCountWithStartDate))) \
                                  years.
                                  """,
                                  table: "PhotoClubHubHTML.Ignite",
                                  bundle: pageLanguageBundle,
                                  comment: "Footer for former members table")
                    } .horizontalAlignment(.center)
                }
                .margin(.top, .small)
            } else {
                Alert {
                    Text { "" }
                }
                .margin(.top, .small)
            }

        }

        FooterText(pageLanguageID: pageLanguageID)

    }

}

extension Members {

    /// Whether the site generates a members page for `club`. This is the one place that decides:
    /// `Level2Pages` generates exactly these pages, and every link to a members page asks here first.
    ///
    /// Two conditions. The club must be active (HTML#279): inactive and possibly inactive clubs keep their
    /// memberships on expertise pages, but get no page of their own. And the page must list someone, meaning
    /// a current member, or a former one providing that former members are shown.
    /// A club whose only listed member has left (fegGemert, Oct 2026) would otherwise get a link,
    /// a count of 0, and a page with an empty table.
    static func hasMembersPage(club: Organization, showFormerMembers: Bool) -> Bool {
        guard club.status == .active else { return false }

        let hasCurrentMembers = club.members.contains { $0.isFormerMember == false }
        let hasFormerMembers = club.members.contains { $0.isFormerMember }
        return hasCurrentMembers || (showFormerMembers && hasFormerMembers)
    }

}

func isFormerMember(roles: MemberRolesAndStatus) -> Bool {
    let status: [MemberStatus: Bool?] = roles.status
    let isFormer: Bool? = status[MemberStatus.former] ?? false // handle missing entry for .former
    return isFormer ?? false // handle isFormer == nil
}
