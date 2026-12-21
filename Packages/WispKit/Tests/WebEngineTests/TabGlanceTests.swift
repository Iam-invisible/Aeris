import Testing
import WebKit
import WebEngine

@MainActor @Suite("Hover preview", .serialized)
struct TabGlanceTests {
    @Test func scrollsTheExistingPageAndDoesNotInventMedia() async throws {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 780, height: 520))
        web.loadHTMLString("<body style='height:3000px'>Preview</body>", baseURL: nil)
        for _ in 0..<100 {
            if (try? await web.evaluateJavaScript("document.body.innerText") as? String) == "Preview" { break }
            try await Task.sleep(for: .milliseconds(30))
        }
        let image = await TabGlance.image(web, scrollingBy: 180)
        #expect(image != nil)
        let offset = try await web.evaluateJavaScript("scrollY") as? Int
        #expect(offset == 180)
        #expect(await !TabGlance.togglePlayback(web))
    }

    @Test func pausesAndResumesBackgroundAudio() async throws {
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 640, height: 400), configuration: config)
        web.loadHTMLString("""
            <audio muted loop></audio>
            <script>
            // One second of silence, no network, device inputs or autoplay prompt.
            const audio = document.querySelector("audio");
            const bytes = new Uint8Array(8044);
            const header = new DataView(bytes.buffer);
            bytes.set(new TextEncoder().encode("RIFF    WAVEfmt "));
            header.setUint32(4, 8036, true);
            header.setUint32(16, 16, true);
            header.setUint16(20, 1, true);
            header.setUint16(22, 1, true);
            header.setUint32(24, 8000, true);
            header.setUint32(28, 8000, true);
            header.setUint16(32, 1, true);
            header.setUint16(34, 8, true);
            bytes.set(new TextEncoder().encode("data"), 36);
            header.setUint32(40, 8000, true);
            bytes.fill(128, 44);
            audio.src = URL.createObjectURL(new Blob([bytes], {type: "audio/wav"}));
            audio.play();
            </script>
            """, baseURL: nil)
        for _ in 0..<100 {
            if (try? await web.evaluateJavaScript("audio.paused") as? Bool) == false { break }
            try await Task.sleep(for: .milliseconds(30))
        }
        #expect(try await web.evaluateJavaScript("audio.paused") as? Bool == false)
        #expect(await TabGlance.togglePlayback(web))
        #expect(try await web.evaluateJavaScript("audio.paused") as? Bool == true)
        #expect(await TabGlance.togglePlayback(web))
        #expect(try await web.evaluateJavaScript("audio.paused") as? Bool == false)
    }
}
