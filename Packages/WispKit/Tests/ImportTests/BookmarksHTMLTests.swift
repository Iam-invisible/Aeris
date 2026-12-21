import Foundation
import Testing
@testable import Import

@Suite("Bookmarks HTML")
struct BookmarksHTMLTests {
    static let chromeExport = """
    <!DOCTYPE NETSCAPE-Bookmark-file-1>
    <!-- This is an automatically generated file. -->
    <META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">
    <TITLE>Bookmarks</TITLE>
    <H1>Bookmarks</H1>
    <DL><p>
        <DT><H3 ADD_DATE="1" LAST_MODIFIED="2" PERSONAL_TOOLBAR_FOLDER="true">Bookmarks bar</H3>
        <DL><p>
            <DT><A HREF="https://bar.example/?a=1&amp;b=2" ADD_DATE="1" ICON="data:image/png;base64,AAAA">Bar &amp; grill</A>
            <DT><H3 ADD_DATE="1">Work &lt;2&gt;</H3>
            <DL><p>
                <DT><A HREF="https://docs.example/">Tom&#39;s &quot;docs&quot; &#x1F4DA;</A>
                <DT><H3>Deep</H3>
                <DL><p>
                    <DT><A href='http://deep.example/'>Deep one</A>
                </DL><p>
                <DT><A HREF="javascript:alert(1)">Bookmarklet</A>
            </DL><p>
            <DT><H3>Empty folder</H3>
            <DT><A HREF="https://after-empty.example/">After empty</A>
        </DL><p>
        <DT><A HREF="https://loose.example/">Loose</A>
        <DD>A description that isn't a title
    </DL><p>
    """

    @Test func readsChromeExport() {
        let bookmarks = BookmarksHTMLImporter.read(Data(Self.chromeExport.utf8))
        #expect(bookmarks.map(\.title) == ["Bar & grill", "Tom's \"docs\" 📚", "Deep one", "After empty", "Loose"])
        #expect(bookmarks.map(\.folder) == [[], ["Work <2>"], ["Work <2>", "Deep"], [], []])
        #expect(bookmarks[0].url.absoluteString == "https://bar.example/?a=1&b=2")
    }

    @Test func dropsFirefoxRootFolders() {
        let html = """
        <DL><p>
          <DT><A HREF="https://menu.example/">In menu</A>
          <DT><H3 PERSONAL_TOOLBAR_FOLDER="true">Bookmarks Toolbar</H3>
          <DL><p><DT><A HREF="https://toolbar.example/">On toolbar</A></DL><p>
          <DT><H3 UNFILED_BOOKMARKS_FOLDER="true">Other Bookmarks</H3>
          <DL><p>
            <DT><H3>Kept</H3>
            <DL><p><DT><A HREF="https://kept.example/">Kept item</A></DL><p>
          </DL><p>
        </DL>
        """
        let bookmarks = BookmarksHTMLImporter.read(Data(html.utf8))
        #expect(bookmarks.map(\.title) == ["In menu", "On toolbar", "Kept item"])
        #expect(bookmarks.map(\.folder) == [[], [], ["Kept"]])
    }

    @Test func toleratesBrokenInput() {
        #expect(BookmarksHTMLImporter.read(Data()).isEmpty)
        #expect(BookmarksHTMLImporter.read(Data("<DL></DL></DL></DL><A HREF=".utf8)).isEmpty)
        let unclosed = BookmarksHTMLImporter.read(Data(#"<DT><A HREF="https://x.example/">X</A><DT><A HREF="https://y.example/">Y"#.utf8))
        #expect(unclosed.map(\.title) == ["X"])
    }

    @Test func decodesEntities() {
        #expect(BookmarksHTMLImporter.decodeEntities("a &amp; b &lt;c&gt; &quot;d&quot; &#39;e&#39; &apos;f&apos;")
            == "a & b <c> \"d\" 'e' 'f'")
        #expect(BookmarksHTMLImporter.decodeEntities("&#233;&#xE9;&#XE9;") == "ééé")
        #expect(BookmarksHTMLImporter.decodeEntities("&unknown; & alone &#xZZ;") == "&unknown; & alone &#xZZ;")
        #expect(BookmarksHTMLImporter.decodeEntities("AT&T") == "AT&T")
    }
}
