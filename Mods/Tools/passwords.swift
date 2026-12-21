import BrowserCore
import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var username = ""
    @State private var password = ""
    @State private var contents: VaultContents?
    @State private var problem = ""
    @State private var site: URL?
    @State private var working = false
    private let vault = PasswordVault.standard()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let contents {
                Text(site?.host ?? "Saved logins").font(.headline)
                if site != nil {
                    TextField("Username", text: $username)
                    SecureField("Password", text: $password)
                    Button("Save new login") { save() }.disabled(password.isEmpty || working)
                }
                ScrollView {
                    ForEach(contents.logins.filter { site == nil || $0.host == site?.host }) { login in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(login.host).bold()
                                Text(login.username)
                            }
                            Spacer()
                            if site != nil { Button("Fill") { fill(login) } }
                        }
                    }
                }
                Button("Lock") { self.contents = nil; password = ""; username = "" }
            } else {
                Button("Unlock passwords") {
                    Task {
                        guard await OwnerCheck.confirm("open saved passwords") else { return }
                        do {
                            if let url = page?.url, url.scheme == "https" { site = url }
                            contents = try await Task.detached { [vault] in try vault.load() }.value
                        } catch { problem = "Couldn’t open the password vault." }
                    }
                }
            }
            Text(problem)
        }
    }

    private func fill(_ login: SavedLogin) {
        Task {
            guard let page, let site, site.host == login.host, site.scheme == "https",
                  await OwnerCheck.confirm("fill a password for " + login.host), page.url == site else { return }
            let script = """
            if (location.protocol !== 'https:' || location.hostname !== host) return false;
            const field = document.querySelector('input[type=password]:not([autocomplete=new-password])');
            if (!field) return false;
            const user = field.form?.querySelector('input[autocomplete=username],input[type=email],input[type=text]');
            if (user) { user.value = username; user.dispatchEvent(new Event('input',{bubbles:true})); }
            field.value = password; field.dispatchEvent(new Event('input',{bubbles:true}));
            return true;
            """
            let success = try? await page.callAsyncJavaScript(script, arguments: ["host": login.host, "username": login.username,
                "password": login.password], in: nil, contentWorld: .world(name: "WispVault")) as? Bool
            problem = success == true ? "" : "No matching sign-in form."
        }
    }

    private func save() {
        guard let host = site?.host, page?.url == site, let old = contents else { return }
        let login = SavedLogin(host: host, username: username, password: password)
        working = true
        Task {
            defer { working = false }
            do {
                let updated = try await Task.detached { [vault] in
                    var fresh = try vault.load()
                    guard fresh == old else { throw PasswordVault.Failure.unreadable }
                    fresh.logins.append(login)
                    try vault.save(fresh)
                    return fresh
                }.value
                if contents != nil { contents = updated }
                password = ""
            } catch { problem = "Couldn’t save. Lock and reopen the vault." }
        }
    }
}
