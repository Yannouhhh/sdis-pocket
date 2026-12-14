//
//  NotificationService.swift
//  SDIS Pocket
//
//  Rappels de révision par notifications locales (aucun serveur).
//

import Foundation
import UserNotifications

enum NotificationService {

    static let dailyReminderID = "sdispocket.daily-review"

    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Programme un rappel quotidien à l'heure choisie.
    static func scheduleDailyReminder(hour: Int, minute: Int, dueCount: Int) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [dailyReminderID])

        let content = UNMutableNotificationContent()
        content.title = "C'est l'heure de réviser 🚒"
        if dueCount > 0 {
            content.body = dueCount == 1
                ? "1 carte vous attend. Quelques minutes suffisent pour garder vos connaissances à jour."
                : "\(dueCount) cartes vous attendent. Quelques minutes suffisent pour garder vos connaissances à jour."
        } else {
            content.body = "Une courte séance de flashcards ou de QCM pour entretenir vos acquis."
        }
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: dailyReminderID, content: content, trigger: trigger)
        try? await center.add(request)
    }

    static func cancelDailyReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [dailyReminderID])
    }

    /// Met à jour le nombre de cartes du prochain rappel si les rappels sont actifs.
    static func refreshIfEnabled(dueCount: Int) async {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: SettingsKeys.remindersEnabled) else { return }
        let hour = defaults.object(forKey: SettingsKeys.reminderHour) as? Int ?? 19
        let minute = defaults.object(forKey: SettingsKeys.reminderMinute) as? Int ?? 0
        await scheduleDailyReminder(hour: hour, minute: minute, dueCount: dueCount)
    }
}
