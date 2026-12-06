import SwiftUI
#if os(iOS)
import Contacts
import ContactsUI

/// The system contact picker. It needs no Contacts permission; Sola Path keeps only the formatted name
/// and the contact's identifier on this phone (never addresses or other fields).
struct ContactPickerView: UIViewControllerRepresentable {
    var onPick: (_ name: String?, _ identifier: String?) -> Void

    func makeUIViewController(context: Context) -> Host {
        Host(onPick: onPick)
    }

    func updateUIViewController(_ controller: Host, context: Context) {}

    final class Host: UIViewController, @MainActor CNContactPickerDelegate {
        let onPick: (String?, String?) -> Void
        private var presented = false

        init(onPick: @escaping (String?, String?) -> Void) {
            self.onPick = onPick
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard !presented else { return }
            presented = true
            let picker = CNContactPickerViewController()
            picker.delegate = self
            present(picker, animated: true)
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let name = CNContactFormatter.string(from: contact, style: .fullName)
                ?? [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
            onPick(name.isEmpty ? nil : name, contact.identifier)
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            onPick(nil, nil)
        }
    }
}
#endif
