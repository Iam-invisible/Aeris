import WebKit

/// A destructive operation needs a stricter check than sleep. No field values leave the web process.
public enum FormEdits {
    @MainActor
    public static func mayLoseInput(in webView: WKWebView) async -> Bool {
        guard webView.url != nil || webView.isLoading else { return false }
        let result = try? await webView.callAsyncJavaScript(probe, arguments: [:], contentWorld: .defaultClient)
        return (result as? Bool) != false
    }

    // Unknown frame contents and unreadable documents are unsafe to discard. Native reset defaults for
    // range, color and single-select controls differ from the attributes on the element.
    private static let probe = """
    function changed(root) {
      for (const e of root.querySelectorAll('*')) {
        if (e.shadowRoot && changed(e.shadowRoot)) return true;
        if (e.localName === 'iframe' || e.localName === 'frame') {
          if (!e.contentDocument || changed(e.contentDocument)) return true;
        }
        if (e.isContentEditable && !e.parentElement?.isContentEditable && e.textContent.trim()) return true;
        if (e.localName === 'select') {
          const options = Array.from(e.options);
          if (e.multiple) {
            if (options.some(o => o.selected !== o.defaultSelected)) return true;
          } else {
            let initial = options.findLastIndex(o => o.defaultSelected);
            if (initial < 0 && e.size <= 1) initial = options.findIndex(o => !o.matches(':disabled'));
            if (e.selectedIndex !== initial) return true;
          }
        }
        if (e.localName === 'textarea' && e.value !== e.defaultValue) return true;
        if (e.localName !== 'input') continue;
        switch (e.type) {
          case 'hidden': case 'submit': case 'reset': case 'button': case 'image': break;
          case 'checkbox': case 'radio': if (e.checked !== e.defaultChecked) return true; break;
          case 'file': if (e.files.length) return true; break;
          case 'range': case 'color': {
            const copy = e.cloneNode(false);
            copy.value = copy.defaultValue;
            if (e.value !== copy.value) return true;
            break;
          }
          default: if (e.value !== e.defaultValue || e.validity.badInput) return true;
        }
      }
      return false;
    }
    return changed(document);
    """
}
