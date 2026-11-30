import SwiftUI
import ZiplineKit

/// Rows of the upload settings. Shared by the app, the share extension and
/// "Settings → Default Options".
///
/// Provides rows, not its own `Form`: the caller puts them in a `Form`, `List` or `DisclosureGroup`.
public struct UploadOptionsForm: View {
    @Binding private var options: UploadOptions
    private let config: ServerPublicConfig
    private let client: ZiplineClient
    private let showsFilename: Bool
    private let offersCustomDate: Bool

    private static let compressionTypes = ["jpg", "png", "webp", "jxl"]
    /// The password goes in a header (`UploadOptions.isValidPassword`).
    public static let passwordError = "Use only English letters, digits and symbols in the password."

    // State derives from `options`, so defaults loaded after appearing also show correctly.
    // These only keep the turned-off values: the suggested time of "Custom Date…" and the last compression.
    @State private var defaultCustomDate = Date.now.addingTimeInterval(86_400)
    @State private var lastCompression = ImageCompression(type: "jpg", percent: 80)

    /// - Parameter offersCustomDate: false for the defaults, because a fixed date soon passes there.
    public init(options: Binding<UploadOptions>, config: ServerPublicConfig, client: ZiplineClient, showsFilename: Bool,
                offersCustomDate: Bool = true) {
        _options = options
        self.config = config
        self.client = client
        self.showsFilename = showsFilename
        self.offersCustomDate = offersCustomDate
    }

    public var body: some View {
        Picker("File Name Format", selection: $options.format) {
            Text("Server Default").tag(FileNameFormat?.none)
            ForEach(FileNameFormat.allCases, id: \.self) { format in
                Text(format.title).tag(FileNameFormat?.some(format))
            }
        }
        .sensoryFeedback(.selection, trigger: options.format)

        Picker("Expiration", selection: $options.expiry) {
            ForEach(expiryChoices, id: \.self) { expiry in
                Text(expiry.title).tag(expiry)
            }
            if offersCustomDate {
                Text("Custom Date…").tag(Expiry.at(customDate.wrappedValue))
            }
        }
        if case .at = options.expiry {
            DatePicker("Expiration Date", selection: customDate, in: customDateRange)
        }

        FolderPicker(client: client, selection: $options.folderID)

        SecureField("Password", text: $options.password.orEmpty())
            .textContentType(.newPassword)
        if !UploadOptions.isValidPassword(options.password) {
            Text(Self.passwordError)
                .fieldErrorStyle()
        }
        LabeledContent("Max Views") {
            TextField("Unlimited", value: $options.maxViews, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
        }

        Toggle("Keep Original Name", isOn: $options.keepOriginalName)
        Toggle("Compatible Image Format (HEIC → JPEG)", isOn: $options.compatibleImages)

        Toggle("Image Compression", isOn: compressionEnabled)
        if let current = options.compression {
            Picker("Compression Type", selection: compression.type) {
                ForEach(Self.compressionTypes, id: \.self) { type in
                    Text(type.uppercased()).tag(type)
                }
            }
            .sensoryFeedback(.selection, trigger: current.type)
            LabeledContent("Quality: \(current.percent)%") {
                Slider(value: compression.percentValue, in: 0...100, step: 5)
                    .accessibilityLabel("Quality")
                    .accessibilityValue("\(current.percent) percent")
            }
        }

        if let domains = config.domains, !domains.isEmpty {
            Picker("Domain", selection: $options.domain) {
                Text("Server Default").tag(String?.none)
                ForEach(domains, id: \.self) { domain in
                    Text(domain).tag(String?.some(domain))
                }
            }
            .sensoryFeedback(.selection, trigger: options.domain)
        }
        if config.files.extensionlessUrls == true {
            Toggle("Link Without Extension", isOn: $options.extensionless)
        }
        if showsFilename {
            TextField("Custom File Name", text: $options.filename.orEmpty())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        Toggle("Copy Link After Upload", isOn: $options.copyLinkWhenDone)
    }

    /// Expiry choices allowed by the server limit; a saved but no longer offered value stays in, so it's visible.
    private var expiryChoices: [Expiry] {
        var choices = Expiry.choices(maxExpiration: config.files.maxExpiration)
        if case .at = options.expiry, offersCustomDate { return choices }
        if !choices.contains(options.expiry) { choices.append(options.expiry) }
        return choices
    }

    /// From now up to the server's `maxExpiration` (if any).
    private var customDateRange: ClosedRange<Date> {
        let limit = config.files.maxExpiration.flatMap(MSDuration.parse)
        return Date.now...(limit.map { Date.now.addingTimeInterval($0) } ?? .distantFuture)
    }

    /// The time of "Custom Date…": the one set, or (not chosen yet) tomorrow as a suggestion.
    private var customDate: Binding<Date> {
        Binding {
            if case .at(let date) = options.expiry { date } else { defaultCustomDate }
        } set: {
            options.expiry = .at($0)
        }
    }

    private var compressionEnabled: Binding<Bool> {
        Binding {
            options.compression != nil
        } set: { isOn in
            if !isOn, let current = options.compression { lastCompression = current }
            options.compression = isOn ? lastCompression : nil
        }
    }

    /// Shown only when compression is on.
    private var compression: Binding<ImageCompression> {
        Binding {
            options.compression ?? lastCompression
        } set: {
            options.compression = $0
        }
    }
}

private extension ImageCompression {
    /// For the slider.
    var percentValue: Double {
        get { Double(percent) }
        set { percent = Int(newValue) }
    }
}
