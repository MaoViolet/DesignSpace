import DesignLibrary
import Security
import SwiftUI

enum ModelSettings {
  static var address: String { UserDefaults.standard.string(forKey: "modelAddress") ?? "" }
  static var model: String { UserDefaults.standard.string(forKey: "modelID") ?? "" }
  static var destination: String? {
    (try? ModelEndpoint(address: address, model: model))?.url.host
  }

  static func client() throws -> ModelClient {
    guard !address.isEmpty, !model.isEmpty else {
      throw LibraryIssue("请先在「模型设置」配置服务地址和模型 ID。")
    }
    let endpoint = try ModelEndpoint(address: address, model: model)
    var data: CFTypeRef?
    var query = keyQuery(endpoint.url)
    query[kSecReturnData as String] = true
    let status = SecItemCopyMatching(query as CFDictionary, &data)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw LibraryIssue("无法读取系统钥匙串（\(status)）。")
    }
    let key = (data as? Data).flatMap { String(data: $0, encoding: .utf8) }
    return ModelClient(endpoint: endpoint, apiKey: key)
  }

  static func save(address: String, model: String, key: String) throws {
    let endpoint = try ModelEndpoint(address: address, model: model)
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    if !key.isEmpty {
      guard key.utf8.count <= 4096, key.utf8.allSatisfy({ (33...126).contains($0) }) else {
        throw LibraryIssue("API Key 不可包含空格或换行。")
      }
      let query = keyQuery(endpoint.url)
      let value = [kSecValueData as String: Data(key.utf8)]
      var status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
      if status == errSecItemNotFound {
        status = SecItemAdd(query.merging(value) { _, new in new } as CFDictionary, nil)
      }
      guard status == errSecSuccess else { throw LibraryIssue("无法保存到系统钥匙串（\(status)）。") }
    }
    UserDefaults.standard.set(endpoint.url.absoluteString, forKey: "modelAddress")
    UserDefaults.standard.set(endpoint.model, forKey: "modelID")
  }

  static func removeKey() throws {
    let endpoint = try ModelEndpoint(address: address, model: model)
    let status = SecItemDelete(keyQuery(endpoint.url) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw LibraryIssue("无法从系统钥匙串移除 API Key（\(status)）。")
    }
  }

  private static func keyQuery(_ endpoint: URL) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "local.designspec.DesignSpec") + ".ModelKey",
      kSecAttrAccount as String: endpoint.absoluteString,
    ]
  }
}

struct ModelSettingsView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var address = ModelSettings.address
  @State private var model = ModelSettings.model
  @State private var key = ""
  @State private var message = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("模型设置").font(.title2.weight(.semibold))
      Form {
        TextField("接口地址", text: $address, prompt: Text("https://服务地址/v1/chat/completions"))
        TextField("模型 ID", text: $model)
        SecureField("API Key", text: $key, prompt: Text("留空沿用已保存的 Key"))
      }
      Text("支持 OpenAI 兼容接口。解读截图需要支持图片的模型。Key 保存在系统钥匙串。")
        .font(.callout).foregroundStyle(.secondary)
      if !message.isEmpty { Text(message).textSelection(.enabled) }
      HStack {
        if ModelSettings.destination != nil {
          Button("移除已保存的 Key") {
            do { try ModelSettings.removeKey(); message = "已移除保存的 Key。" }
            catch { message = error.localizedDescription }
          }.disabled(address != ModelSettings.address)
        }
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("保存") {
          do { try ModelSettings.save(address: address, model: model, key: key); dismiss() }
          catch { message = error.localizedDescription }
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 560)
  }
}
