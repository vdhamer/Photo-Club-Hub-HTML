TO-DO

* Update ReleaseNotes to 3.0.0

---------------------------------------------------------------------------

### 3.0.0 (GitHub commit ???????) ??-??-2026

USER-FACING

* Membership dates and years on a generated site no longer depend on the time zone of the Mac that generates it. West of GMT they came out a day early, so a membership starting on 2020-01-01 read 2019.
* The Country column of the club table now reads "Country?" for an organization whose address has not been reverse-geocoded yet, where it was previously blank. Those rows still sort to the top rather than among the C's, so they stay visible as a group: the displayed string and the sort key are deliberately different questions (Photo-Club-Hub#827).
* The generated site is published into a `/hub` subdirectory of the selected host instead of at its root, so a page moves from `<host>/nl/clubs` to `<host>/hub/nl/clubs`. This matters because the published hosts serve this app's output from inside a site that is not ours: at the root, this site's `index.html`, `robots.txt`, `sitemap.xml` and `favicon.png` land beside the host site's own, and `index.html` wins over `index.php` under the usual `DirectoryIndex` order, so publishing would have replaced the home page of the site hosting us. Previewing is unaffected, because `TargetHost.url(forPath:)` deliberately ignores the path for `.localhost`, whose document root is the generated site itself. Note that the subdirectory name is part of every published URL, including any that have been printed (HTML#260). First published this way on 8 September 2026, to `www.fcdegender.nl/hub`; the previously published `/clubs`, `/expertises`, `/fgDeGender` and `/fgWaalre` paths now redirect there with a 301.
* *Preview website* is available only when `Build/` holds a site generated for localhost. A site generated for a published host puts every link under `/hub/`, which the preview server doesn't have, so its pages would load unstyled and every link would fail. The app checks the site on disk (`sitemap.xml`) rather than Settings, so a localhost build stays previewable after you switch the target or relaunch.
* The generated `sitemap.xml` is now well-formed XML, so search engines can read it. A path holding a literal `&` was written into `<loc>` unescaped, and there is exactly one such path: the expertise whose canonical `idString` is `Black & white`. Because a crawler accepts or rejects a sitemap as a whole rather than skipping the offending entry, that single character cost the site all 105 of its entries, and had done so for as long as the file has been generated (HTML#260 found it while checking a publish).
* Every page's `rel="canonical"`, `og:url` and `sitemap.xml` entry now ends in a `/`, and the `fcdegender.nl` host is written in lowercase. Each page is generated as `<path>/index.html`, so the web server answers the slashless URL with a 301 to the slashed one. The site had been naming the redirecting form everywhere, which Search Console reported (26 October 2026) as "Page with redirect" for the sitemap entries and "Duplicate without user-selected canonical" for the pages whose canonical pointed at a redirect. After republishing, resubmit `https://www.fcdegender.nl/hub/sitemap.xml` in Search Console and use *Validate fix* on those two reasons. The other reasons in that mail are not caused by this site: no `/hub/` page has a robots meta tag, and `/hub/robots.txt` allows everything (HTML#276).

* Members with no portfolio photo now show a placeholder that a browser will actually load. The Data package returned an `http://`-only URL for them, which browsers drop on a site served over https (vdhamer/Photo-Club-Hub-Data#52, HTML#264). The image is square now as well, so the 1:1 cell no longer crops and upscales it.
* A club whose listed members have all left no longer shows up in the club list with a link and a member count of 0, leading to a members page with an empty table. A club now gets a members page only if that page would list someone: a current member, or a former one while *Show former members* is on. Before, any known member counted, former ones included. Found when fegGemert's only listed member left the club (October 2026).
* On macOS 27 the app window no longer shows a white strip and a blurred band between the toolbar and the lists. The club and member lists now run up to the toolbar and scroll underneath it. The cause was a `.padding()` around the whole window content: it had been there since 2024 and was harmless until macOS 27, whose lists reserve room under the toolbar for the scroll-edge blur. With the lists pushed down by the padding, that reserved room appeared as a blurred band in mid-window. Only the footer is padded now.
* Role and status badges next to member names (chairman, deceased, former, …) now appear in the language of the page. On `nl/clubs/fgDeGender/` they read "voorzitter" rather than "chairman". The generator had asked the Data package for the name in the system locale of the Mac running it (`displayNameForAppUI`), which is English, instead of in the page's language (`displayNameForHTML(languageBundle:)`). The "deceased" badge on expertise pages had the same fault (HTML#280).
* On expertise pages, the caption under each portfolio picture ("Member of Fotogroep Argus ('s-Hertogenbosch)") is now in the language of the page, words and town alike, so `nl/` pages read "Lid van …" and show the club's town as Dutch speakers know it ([Data#99](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/99)).
* Club names, towns and countries are shown with plain apostrophes, quotes and hyphens, so a visitor's browser Find matches what they type: "Dia- en Fotoclub 's-Gravenzande" rather than "’s-Gravenzande" ([Data#100](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/100)).
* Clubs and museums that have stopped, or may have stopped, are no longer listed or counted, and get no club page. The iOS app has hidden them by default since 3.0.5 (HTML#279).
* Organizations that turned out not to be photo clubs (status `rejected`) appear nowhere on the site. Their members are left out of the expertise pages and counts, unless they also belong to another club (HTML#279).
* An expertise page no longer has captions linking to a club page that doesn't exist. Before, this happened for a club whose members were all former members, when *Show former members* was off (HTML#279).

STRUCTURAL

* The Country and Town cells read `Organization.localizedCountry(for:)` and `localizedTown(for:)` instead of reaching past them to the underscored `localizedCountry_` / `localizedTown_`. The fallback for a missing `LocalizedAddress` row now lives in the package, shared with the iOS app, rather than being spelled out at each call site. The Town cell keeps its own diacritic handling, which applies to the JSON-supplied name but deliberately not to a geocoded one, so it still tests for the row rather than reading through the accessor alone.
* The sitemap fix lives in the **Ignite fork** (`Sources/Ignite/Publishing/SiteMapGenerator.swift`), not in this repo, because the file is produced entirely inside Ignite with no seam this app could override. It escapes `&`, `<` and `>` before interpolation rather than percent-encoding the path, deliberately: `&` is legal in a URL path segment (RFC 3986 sub-delims), so the generated links were always correct and only the XML was wrong — escaping leaves every link byte-identical. A regression test came with it (`Tests/IgniteTests/SiteMapGeneratorTests.swift`), asserting that the output *parses* as XML rather than merely containing the right substring. **The bug is still present in upstream Ignite as of September 2026**, so an Ignite update has to carry this change forward rather than assume it arrived; the fork's own comment says so at the call site.
* The trailing-slash fix also lives in the **Ignite fork**, in two places: `PublishingContext.render(_:)` builds `Page.url` with `appending(path:directoryHint: .isDirectory)` (which feeds both `canonical` and `og:url`, and turns the home page's empty path into `<site>/`), and `SiteMapGenerator` adds a slash to any path lacking one. A regression test, `testPageEntriesEndInSlash` in `SiteMapGeneratorTests`, covers the sitemap half. As with the `&` fix, upstream Ignite has the same behaviour, so an Ignite update has to carry this change forward. It sits on the fork's `fix/canonical-trailing-slash` branch, which must be merged before a release build picks it up.
* Built using v3.11.1 of the Photo Club Hub Data package ([release notes](https://github.com/vdhamer/Photo-Club-Hub-Data/releases/tag/v3.11.1)). Its 3.11.1 part stops nearly every organization being unnecessarily saved again when unchanged data is reloaded ([Data#123](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/123)), and an empty `maintainerEmail` now leaves a stored address alone. Its model `3_11_1` is identical to `3_11_0`. Its 3.11.0 part provides `PhotographerExpertise.inScopeFetchRequest(expertiseID:)`, with which the expertise pages list photographers and the expertises page counts them. This app had its own copy (HTML#279), deleted in the commit that resolved 3.11.0, because with both copies the call is ambiguous ([Data#124](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/124)). The same part brings `isTemplate` and `OrganizationTrait` ([Data#111](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/111)), which this app doesn't use yet (HTML#281), and model `3_11_0`, which migrates an existing store in place. Its 3.10.0 part brought `Organization.status` and predicates such as `Organization.activePredicate` ([Data#116](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/116)), which the pages use to select organizations, and model `3_10_0`. In its 3.9.0 part, `roleDescriptionOfClubTown` now takes the page's `Language` instead of a bundle, so `ExpertisePage` looks up that `Language` once per page ([Data#99](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/99)). The Core Data model `3_9_0` renames the removal flags to `obsolete` ([Data#39](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/39)) and migrates an existing store in place; this app needs no data reset. Level 1 headers may now ask for a newer Data package (`minimumDataPackageVersion`, [Data#107](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/107)); telling the maintainer is HTML#282. Only the Data pin moved in this resolve. Its 3.8.0 part brought two new packages, WebURL (`karwa/swift-url` 0.4.2) and `apple/swift-system` 1.8.1 ([Data#93](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/93)), and model `3_8_0`. The localized town in members page titles is still to come (Data#88).

KNOWN ISSUES

* The navigation bar's *Stats* item links to `/<lang>/statistics`, a page the generator does not build, so it is a 404 on every generated page. A deliberate placeholder from before the site was published (HTML#263).
* Members of a club that has stopped still appear on the expertise pages, with nothing to show that the club has stopped ([Data#115](https://github.com/vdhamer/Photo-Club-Hub-Data/issues/115)).

DOCUMENTATION

* `Level0Pages.swift`: the comment giving the published location of the expertises pages now says `/hub/nl/expertises` instead of the pre-migration path.
* `CLAUDE.md` names the fourth repo, Photo-Club-Hub-Project, for project-wide work (Photo-Club-Hub-Project#1).

---------------------------------------------------------------------------

### 2.11.3 (GitHub commit ecf3d67) 07-08-2026

USER-FACING

* Filling the database — at launch and via the Actions → Fill database menu item — now shows a progress spinner, and finishes only once every club has finished loading. Previously the loaders were fire-and-forget, so there was no moment at which the load was known to be complete.
- About - app now has an About window showing versioning information.

STRUCTURAL

* Level 0 → Level 1 → Level 2 sequencing moved from `DispatchGroup` plus `notify(queue: .main)` to async/await, so the app stopped using a second concurrency model alongside the iOS app's.
* All fourteen club loaders now call their awaitable `static load()` rather than the fire-and-forget initializers.
* The sequencing then moved out of this app entirely: `loadClubsAndMembers()` is now a call to `LevelLoader.loadAllLevels()` (Data#12). `loadLevels0To2()`, the fourteen-club list and this app's `makeBgContext` are gone — 136 fewer lines in `Photo_Club_Hub_HTMLApp.swift`. The background contexts' merge policy is now the package's choice rather than this app's, which ends a silent disagreement with the iOS app about it.
* Built using v2.11.4 of the Photo Club Hub Data package.

DOCUMENTATION

* CLAUDE.md: the "CoreData loading architecture" section describes the async/await sequencing rather than the `DispatchGroup`.
* Release notes for the HTML app created.

---------------------------------------------------------------------------

Releases before 2.11.3 predate this file. See the git tags and their GitHub release descriptions.
