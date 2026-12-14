//
//  PrintService.swift
//  SDIS Pocket
//
//  Impression (AirPrint) ou export PDF des fiches via le panneau iOS.
//

import UIKit

enum PrintService {

    static func printText(_ text: String, title: String) {
        let escaped = text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\n", with: "<br>")
        printHTML("<p>\(escaped)</p>", title: title)
    }

    static func printHTML(_ body: String, title: String, image: UIImage? = nil) {
        var imageTag = ""
        if let image, let data = image.jpegData(compressionQuality: 0.8) {
            imageTag = "<p><img src=\"data:image/jpeg;base64,\(data.base64EncodedString())\" style=\"max-width:100%;\"></p>"
        }
        let html = """
        <html><head><meta charset="utf-8"><style>
        body { font-family: -apple-system, Helvetica; font-size: 11pt; color: #0B1A33; }
        h1 { color: #C8102E; font-size: 18pt; border-bottom: 2px solid #C8102E; padding-bottom: 4pt; }
        h2 { font-size: 14pt; color: #0B1A33; } h3 { font-size: 12pt; }
        table { border-collapse: collapse; width: 100%; } td, th { border: 1px solid #999; padding: 4pt; }
        .footer { margin-top: 18pt; font-size: 8pt; color: #666; }
        </style></head><body>
        <h1>\(title)</h1>
        \(imageTag)
        \(body)
        <p class="footer">Fiche personnelle SDIS Pocket — ne remplace pas les documents officiels du SDIS.</p>
        </body></html>
        """
        let info = UIPrintInfo.printInfo()
        info.outputType = .general
        info.jobName = title
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printFormatter = UIMarkupTextPrintFormatter(markupText: html)
        controller.present(animated: true, completionHandler: nil)
    }

    /// Conversion Markdown simple → HTML pour l'impression des fiches.
    static func markdownToHTML(_ markdown: String) -> String {
        var html: [String] = []
        var inList = false
        var inTable = false

        func closeBlocks() {
            if inList { html.append("</ul>"); inList = false }
            if inTable { html.append("</table>"); inTable = false }
        }

        func inline(_ text: String) -> String {
            var result = text
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            result = result.replacingOccurrences(of: #"\*\*(.+?)\*\*"#, with: "<b>$1</b>", options: .regularExpression)
            result = result.replacingOccurrences(of: #"\*(.+?)\*"#, with: "<i>$1</i>", options: .regularExpression)
            result = result.replacingOccurrences(of: #"==(.+?)=="#, with: "<mark>$1</mark>", options: .regularExpression)
            return result
        }

        for rawLine in markdown.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("|") {
                if !inTable { closeBlocks(); html.append("<table>"); inTable = true }
                let cells = line.trimmingCharacters(in: CharacterSet(charactersIn: "|"))
                    .components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if cells.allSatisfy({ $0.allSatisfy { $0 == "-" || $0 == ":" } }) { continue }
                html.append("<tr>" + cells.map { "<td>\(inline($0))</td>" }.joined() + "</tr>")
                continue
            }
            if line.hasPrefix("- ") || line.hasPrefix("• ") || line.hasPrefix("* ") {
                if inTable { html.append("</table>"); inTable = false }
                if !inList { html.append("<ul>"); inList = true }
                html.append("<li>\(inline(String(line.dropFirst(2))))</li>")
                continue
            }
            closeBlocks()
            if line.hasPrefix("### ") { html.append("<h3>\(inline(String(line.dropFirst(4))))</h3>") }
            else if line.hasPrefix("## ") { html.append("<h2>\(inline(String(line.dropFirst(3))))</h2>") }
            else if line.hasPrefix("# ") { html.append("<h2>\(inline(String(line.dropFirst(2))))</h2>") }
            else if line.isEmpty { html.append("<br>") }
            else { html.append("<p>\(inline(line))</p>") }
        }
        closeBlocks()
        return html.joined(separator: "\n")
    }
}
