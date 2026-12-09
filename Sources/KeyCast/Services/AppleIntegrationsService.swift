import Foundation
import AppKit
import EventKit
import Contacts
import CoreServices

public struct CalendarEventItem: Identifiable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let calendarName: String
    public let location: String?
    public let meetingURL: URL?
    public let isAllDay: Bool
}

public struct ContactItem: Identifiable {
    public let id: String
    public let fullName: String
    public let emails: [String]
    public let phones: [String]
    public let organization: String
}

/// Integrates native macOS Calendar (EventKit), Contacts, Dictionary (CoreServices), and Apple Shortcuts.
public final class AppleIntegrationsService: ObservableObject {
    public static let shared = AppleIntegrationsService()

    private let eventStore = EKEventStore()
    private let contactStore = CNContactStore()

    // MARK: - Dictionary
    public func defineWord(_ word: String) -> String? {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let range = CFRangeMake(0, trimmed.utf16.count)
        guard let cfDef = DCSCopyTextDefinition(nil, trimmed as CFString, range) else {
            return nil
        }
        return cfDef.takeRetainedValue() as String
    }

    // MARK: - Calendar
    public func fetchUpcomingEvents(days: Int = 7, completion: @escaping ([CalendarEventItem], String?) -> Void) {
        let status = EKEventStore.authorizationStatus(for: .event)
        let fetchBlock = {
            let start = Calendar.current.startOfDay(for: Date())
            let end = Calendar.current.date(byAdding: .day, value: days, to: start) ?? Date()
            let predicate = self.eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
            let events = self.eventStore.events(matching: predicate)
                .sorted { $0.startDate < $1.startDate }
                .map { ev in
                    CalendarEventItem(
                        id: ev.eventIdentifier ?? UUID().uuidString,
                        title: ev.title ?? "(No Title)",
                        startDate: ev.startDate,
                        endDate: ev.endDate,
                        calendarName: ev.calendar?.title ?? "Calendar",
                        location: ev.location,
                        meetingURL: ev.url ?? self.extractMeetingURL(from: (ev.location ?? "") + " " + (ev.notes ?? "")),
                        isAllDay: ev.isAllDay
                    )
                }
            DispatchQueue.main.async {
                completion(events, nil)
            }
        }

        if status == .fullAccess || status == .authorized {
            DispatchQueue.global(qos: .userInitiated).async(execute: fetchBlock)
        } else if status == .notDetermined {
            eventStore.requestFullAccessToEvents { granted, error in
                if granted {
                    DispatchQueue.global(qos: .userInitiated).async(execute: fetchBlock)
                } else {
                    DispatchQueue.main.async {
                        completion([], error?.localizedDescription ?? "Calendar access denied.")
                    }
                }
            }
        } else {
            completion([], "Calendar access denied. Enable in System Settings → Privacy & Security → Calendars.")
        }
    }

    public func createEvent(title: String, start: Date, durationMinutes: Int = 30, completion: @escaping (Bool, String?) -> Void) {
        let status = EKEventStore.authorizationStatus(for: .event)
        guard status == .fullAccess || status == .authorized else {
            completion(false, "Calendar permission required.")
            return
        }
        let ev = EKEvent(eventStore: eventStore)
        ev.title = title
        ev.startDate = start
        ev.endDate = start.addingTimeInterval(TimeInterval(durationMinutes * 60))
        ev.calendar = eventStore.defaultCalendarForNewEvents
        do {
            try eventStore.save(ev, span: .thisEvent)
            completion(true, nil)
        } catch {
            completion(false, error.localizedDescription)
        }
    }

    private func extractMeetingURL(from text: String) -> URL? {
        let pattern = #"https://[^\s<>"]*(zoom\.us|meet\.google\.com|teams\.microsoft\.com|webex\.com)[^\s<>"]*"#
        if let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
            return URL(string: String(text[range]))
        }
        return nil
    }

    // MARK: - Contacts
    public func searchContacts(query: String, completion: @escaping ([ContactItem], String?) -> Void) {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        let fetchBlock = {
            let keys: [CNKeyDescriptor] = [
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactOrganizationNameKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor
            ]
            var results: [ContactItem] = []
            do {
                let req = CNContactFetchRequest(keysToFetch: keys)
                if !query.isEmpty {
                    req.predicate = CNContact.predicateForContacts(matchingName: query)
                }
                try self.contactStore.enumerateContacts(with: req) { c, stop in
                    let full = [c.givenName, c.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                    let name = full.isEmpty ? c.organizationName : full
                    results.append(ContactItem(
                        id: c.identifier,
                        fullName: name.isEmpty ? "Unnamed Contact" : name,
                        emails: c.emailAddresses.map { String($0.value) },
                        phones: c.phoneNumbers.map { $0.value.stringValue },
                        organization: c.organizationName
                    ))
                    if results.count >= 50 { stop.pointee = true }
                }
                DispatchQueue.main.async { completion(results, nil) }
            } catch {
                DispatchQueue.main.async { completion([], error.localizedDescription) }
            }
        }

        if status == .authorized {
            DispatchQueue.global(qos: .userInitiated).async(execute: fetchBlock)
        } else if status == .notDetermined {
            contactStore.requestAccess(for: .contacts) { granted, error in
                if granted {
                    DispatchQueue.global(qos: .userInitiated).async(execute: fetchBlock)
                } else {
                    DispatchQueue.main.async { completion([], error?.localizedDescription ?? "Contacts access denied.") }
                }
            }
        } else {
            completion([], "Contacts access denied. Enable in System Settings → Privacy & Security → Contacts.")
        }
    }

    public func createContact(firstName: String, lastName: String, email: String, phone: String, completion: @escaping (Bool, String?) -> Void) {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        guard status == .authorized else {
            completion(false, "Contacts permission required.")
            return
        }
        let contact = CNMutableContact()
        contact.givenName = firstName
        contact.familyName = lastName
        if !email.trimmingCharacters(in: .whitespaces).isEmpty {
            contact.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: email as NSString)]
        }
        if !phone.trimmingCharacters(in: .whitespaces).isEmpty {
            contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMain, value: CNPhoneNumber(stringValue: phone))]
        }
        let saveReq = CNSaveRequest()
        saveReq.add(contact, toContainerWithIdentifier: nil)
        do {
            try contactStore.execute(saveReq)
            completion(true, nil)
        } catch {
            completion(false, error.localizedDescription)
        }
    }

    // MARK: - Apple Shortcuts
    public func listShortcuts(completion: @escaping ([String]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            proc.arguments = ["list"]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = Pipe()
            do {
                try proc.run()
                proc.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let str = String(data: data, encoding: .utf8) ?? ""
                let list = str.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                DispatchQueue.main.async { completion(list) }
            } catch {
                DispatchQueue.main.async { completion([]) }
            }
        }
    }

    public func runShortcut(named name: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            proc.arguments = ["run", name]
            try? proc.run()
            DispatchQueue.main.async {
                HUDController.shared.show(message: "Running \"\(name)\"", symbol: "square.stack.3d.up")
            }
        }
    }
}
