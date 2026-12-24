//
//  ComposeViewControllerInput.swift
//  FlowCrypt
//
//  Created by Anton Kharchevskyi on 04/03/2020.
//  Copyright © 2017-present FlowCrypt a. s. All rights reserved.
//

import Foundation

struct ComposeMessageInput: Equatable {
    static let empty = Self(type: .idle)

    struct MessageQuoteInfo: Equatable {
        static let decryptedQuoteBoundary = "\u{2063}FC_DECRYPTED_QUOTE_BOUNDARY\u{2063}"

        let id: Identifier?
        let recipients: [Recipient]
        let ccRecipients: [Recipient]
        let bccRecipients: [Recipient]
        let sender: Recipient?
        let subject: String?
        let sentDate: Date
        let text: String
        let threadId: String?
        let replyToMsgId: String?
        let inReplyTo: String?
        let rfc822MsgId: String?
        let draftId: Identifier?
        let shouldEncrypt: Bool
        let hasEncryptedContent: Bool
        let attachments: [MessageAttachment]
    }

    enum InputType: Equatable {
        case idle
        case reply(MessageQuoteInfo)
        case forward(MessageQuoteInfo)
        case draft(MessageQuoteInfo)

        var isForward: Bool {
            if case .forward = self { return true }
            return false
        }
    }

    let type: InputType

    var subject: String? {
        type.info?.subject
    }

    var sender: String? {
        type.info?.sender?.email
    }

    var text: String? {
        type.info?.text
    }

    var isPgp: Bool {
        text?.isPgp ?? false
    }

    var replyToMsgId: String? {
        type.info?.replyToMsgId
    }

    var inReplyTo: String? {
        type.info?.inReplyTo
    }

    var threadId: String? {
        type.info?.threadId
    }

    var attachments: [MessageAttachment] {
        type.info?.attachments ?? []
    }

    var hasDecryptedSourceContent: Bool {
        type.info?.hasEncryptedContent ?? false
    }

    func removingDecryptedQuoteIfNeeded(from content: String?, isPlain: Bool) -> String? {
        guard let content else {
            return content
        }
        let contentWithoutBoundary = content.replacingOccurrences(
            of: MessageQuoteInfo.decryptedQuoteBoundary,
            with: ""
        )
        guard isPlain, hasDecryptedSourceContent else {
            return contentWithoutBoundary
        }
        if let boundaryRange = content.range(of: MessageQuoteInfo.decryptedQuoteBoundary) {
            return String(content[..<boundaryRange.lowerBound])
        }
        let quote = quotedText
        if !quote.isEmpty, let quoteRange = content.range(of: quote) {
            return String(content[..<quoteRange.lowerBound]) + String(content[quoteRange.upperBound...])
        }
        let intro = quotedIntro
        if !intro.isEmpty, let introRange = content.range(of: intro) {
            return String(content[..<introRange.lowerBound])
        }
        return contentWithoutBoundary
    }

    func attachmentsForSending(_ attachments: [MessageAttachment], isPlain: Bool) -> [MessageAttachment] {
        guard isPlain, hasDecryptedSourceContent else {
            return attachments
        }
        let sourceAttachmentIds = Set(self.attachments.map(\.id))
        return attachments.filter { !sourceAttachmentIds.contains($0.id) }
    }
    
    private var quotedIntro: String {
        guard let info = self.type.info else { return "" }

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .none

        let date = dateFormatter.string(from: info.sentDate)

        dateFormatter.dateStyle = .none
        dateFormatter.timeStyle = .short
        let time = dateFormatter.string(from: info.sentDate)

        let from = info.sender?.formatted ?? "unknown sender"

        return "\n\n"
            + "compose_quote_from".localizeWithArguments(date, time, from)
            + "\n"
    }

    var quotedText: String {
        guard let info = self.type.info else { return "" }

        let message = " > " + info.text.replacingOccurrences(of: "\n", with: "\n > ")

        return quotedIntro + message
    }
}

extension ComposeMessageInput {
    func successfullySentToast(isEncrypted: Bool) -> String {
        switch type {
        case .idle, .draft:
            let label = isEncrypted ? "compose_encrypted_sent" : "compose_message_sent"
            return label.localized
        case .forward:
            return "compose_forward_successful".localized
        case .reply:
            return "compose_reply_successful".localized
        }
    }
}

extension ComposeMessageInput {
    var isQuote: Bool {
        switch type {
        case .reply, .forward:
            return true
        case .idle, .draft:
            return false
        }
    }

    var shouldFocusTextNode: Bool {
        switch type {
        case .reply:
            return true
        case .idle, .forward, .draft:
            return false
        }
    }
}

extension ComposeMessageInput.InputType {
    var info: ComposeMessageInput.MessageQuoteInfo? {
        switch self {
        case .idle:
            return nil
        case let .reply(info), let .forward(info), let .draft(info):
            return info
        }
    }
}

extension ComposeMessageInput.MessageQuoteInfo {
    static func sourceContainsEncryptedContent(
        processedType: ProcessedMessage.MessageType?,
        message: Message
    ) -> Bool {
        processedType == .encrypted
            || message.hasEncryptedMsgAttachment
            || message.attachments.contains(where: \.isEncrypted)
    }

    init(message: Message, processed: ProcessedMessage? = nil) {
        self.id = message.identifier
        self.recipients = message.to
        self.ccRecipients = message.cc
        self.bccRecipients = message.bcc
        self.sender = message.sender
        self.subject = message.subject
        self.sentDate = message.date
        self.text = processed?.text ?? message.body.text
        self.threadId = message.threadId
        self.rfc822MsgId = message.rfc822MsgId
        self.draftId = message.draftId
        self.replyToMsgId = message.replyToMsgId
        self.inReplyTo = message.inReplyTo
        self.shouldEncrypt = message.isPgp
        self.hasEncryptedContent = Self.sourceContainsEncryptedContent(
            processedType: processed?.type,
            message: message
        )
        self.attachments = processed?.attachments ?? message.attachments
    }
}
