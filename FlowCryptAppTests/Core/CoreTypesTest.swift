//
//  CoreTypesTest.swift
//  FlowCryptTests
//
//  Created by Anton Kharchevskyi on 20/07/2020.
//  Copyright © 2017-present FlowCrypt a. s. All rights reserved.
//

@testable import FlowCrypt
import Foundation
import XCTest

class CoreTypesTest: XCTestCase {

    func test_sendable_msg_copy() {
        let msg = SendableMsg(
            text: "this is message",
            html: "<b>this is message</b>",
            to: ["some@gmail.com"],
            cc: [],
            bcc: [],
            from: "from@gmail.com",
            subject: "Some subject",
            replyToMsgId: nil,
            inReplyTo: nil,
            atts: [],
            pubKeys: ["public key"],
            signingPrv: nil,
            password: "123"
        )

        let copyBody = SendableMsgBody(
            text: "another message",
            html: "<b>another message</b>"
        )
        let copyAttachments = [SendableMsg.Attachment(
            name: "test.txt",
            type: "text/plain",
            base64: "test".data().base64EncodedString()
        )]
        let copyPubKeys = ["another key"]

        let msgCopy = msg.copy(
            body: copyBody,
            atts: copyAttachments,
            pubKeys: copyPubKeys,
            includeBcc: true
        )

        XCTAssertEqual(msgCopy.text, copyBody.text)
        XCTAssertEqual(msgCopy.html, copyBody.html)
        XCTAssertEqual(msgCopy.atts, copyAttachments)
        XCTAssertEqual(msgCopy.pubKeys, copyPubKeys)
        XCTAssertEqual(msgCopy.to, msg.to)
        XCTAssertEqual(msgCopy.from, msg.from)
        XCTAssertEqual(msgCopy.subject, msg.subject)
        XCTAssertEqual(msgCopy.password, msg.password)
    }

    func test_reply_plain_excludes_decrypted_quote() {
        let quotedText = "Decrypted quoted content"
        let info = ComposeMessageInput.MessageQuoteInfo(
            id: nil,
            recipients: [],
            ccRecipients: [],
            bccRecipients: [],
            sender: nil,
            subject: "Re: test",
            sentDate: Date(),
            text: quotedText,
            threadId: nil,
            replyToMsgId: nil,
            inReplyTo: nil,
            rfc822MsgId: nil,
            draftId: nil,
            shouldEncrypt: true,
            hasEncryptedContent: true,
            attachments: []
        )
        let input = ComposeMessageInput(type: .reply(info))
        let content = "My reply" + input.quotedText
        let plainContent = input.removingDecryptedQuoteIfNeeded(from: content, isPlain: true)
        XCTAssertEqual(plainContent, "My reply")
        let encryptedContent = input.removingDecryptedQuoteIfNeeded(from: content, isPlain: false)
        XCTAssertEqual(encryptedContent, content)
    }

    func test_reply_plain_excludes_edited_decrypted_quote_using_boundary() {
        let info = ComposeMessageInput.MessageQuoteInfo(
            id: nil,
            recipients: [],
            ccRecipients: [],
            bccRecipients: [],
            sender: nil,
            subject: "Re: test",
            sentDate: Date(),
            text: "Decrypted quoted content",
            threadId: nil,
            replyToMsgId: nil,
            inReplyTo: nil,
            rfc822MsgId: nil,
            draftId: nil,
            shouldEncrypt: true,
            hasEncryptedContent: true,
            attachments: []
        )
        let input = ComposeMessageInput(type: .reply(info))
        let content = "My reply"
            + ComposeMessageInput.MessageQuoteInfo.decryptedQuoteBoundary
            + input.quotedText
            + " edited quote text"
        let plainContent = input.removingDecryptedQuoteIfNeeded(from: content, isPlain: true)
        XCTAssertEqual(plainContent, "My reply")
        let encryptedContent = input.removingDecryptedQuoteIfNeeded(from: content, isPlain: false)
        XCTAssertEqual(
            encryptedContent,
            "My reply" + input.quotedText + " edited quote text"
        )
    }

    func test_non_encrypted_source_preserves_quote_and_attachments() {
        let attachment = MessageAttachment(name: "note.txt", data: Data("note".utf8))
        let info = ComposeMessageInput.MessageQuoteInfo(
            id: nil,
            recipients: [],
            ccRecipients: [],
            bccRecipients: [],
            sender: nil,
            subject: "Re: test",
            sentDate: Date(),
            text: "Plain quoted content",
            threadId: nil,
            replyToMsgId: nil,
            inReplyTo: nil,
            rfc822MsgId: nil,
            draftId: nil,
            shouldEncrypt: false,
            hasEncryptedContent: false,
            attachments: [attachment]
        )
        let input = ComposeMessageInput(type: .reply(info))
        let content = "My reply" + input.quotedText
        XCTAssertEqual(input.removingDecryptedQuoteIfNeeded(from: content, isPlain: true), content)
        XCTAssertEqual(input.attachmentsForSending([attachment], isPlain: true).count, 1)
    }

    func test_encrypted_attachment_marks_source_as_encrypted() {
        let attachment = MessageAttachment(name: "secret.pgp", data: Data("secret".utf8), treatAs: "encryptedFile")
        let message = Message(
            identifier: .random,
            date: Date(),
            sender: nil,
            subject: "test",
            size: nil,
            labels: [],
            attachmentIds: [],
            body: MessageBody(text: "", html: nil, attachment: nil),
            attachments: [attachment]
        )
        XCTAssertTrue(
            ComposeMessageInput.MessageQuoteInfo.sourceContainsEncryptedContent(
                processedType: .plain,
                message: message
            )
        )
    }

    func test_hidden_decrypted_forward_has_no_sendable_content() {
        let attachment = MessageAttachment(name: "secret.txt", data: Data("secret".utf8))
        let info = ComposeMessageInput.MessageQuoteInfo(
            id: nil,
            recipients: [],
            ccRecipients: [],
            bccRecipients: [],
            sender: nil,
            subject: "Fwd: test",
            sentDate: Date(),
            text: "Decrypted forwarded content",
            threadId: nil,
            replyToMsgId: nil,
            inReplyTo: nil,
            rfc822MsgId: nil,
            draftId: nil,
            shouldEncrypt: true,
            hasEncryptedContent: true,
            attachments: [attachment]
        )
        let input = ComposeMessageInput(type: .forward(info))
        let content = ComposeMessageInput.MessageQuoteInfo.decryptedQuoteBoundary + input.quotedText
        let plainContent = input.removingDecryptedQuoteIfNeeded(from: content, isPlain: true)
        let plainAttachments = input.attachmentsForSending(input.attachments, isPlain: true)
        XCTAssertFalse((plainContent?.hasContent ?? false) || !plainAttachments.isEmpty)
    }

    func test_plain_send_excludes_decrypted_forwarded_attachments() {
        let sourceAttachment = MessageAttachment(name: "secret.txt", data: Data("secret".utf8))
        let userAttachment = MessageAttachment(name: "note.txt", data: Data("note".utf8))
        let info = ComposeMessageInput.MessageQuoteInfo(
            id: nil,
            recipients: [],
            ccRecipients: [],
            bccRecipients: [],
            sender: nil,
            subject: "Fwd: test",
            sentDate: Date(),
            text: "Decrypted forwarded content",
            threadId: nil,
            replyToMsgId: nil,
            inReplyTo: nil,
            rfc822MsgId: nil,
            draftId: nil,
            shouldEncrypt: true,
            hasEncryptedContent: true,
            attachments: [sourceAttachment]
        )
        let input = ComposeMessageInput(type: .forward(info))
        let plainAttachments = input.attachmentsForSending([sourceAttachment, userAttachment], isPlain: true)
        XCTAssertEqual(plainAttachments.map(\.name), ["note.txt"])
        let encryptedAttachments = input.attachmentsForSending([sourceAttachment, userAttachment], isPlain: false)
        XCTAssertEqual(encryptedAttachments.map(\.name), ["secret.txt", "note.txt"])
    }

    func test_get_unique_by_fingerprint_by_prefering_latest_last_modified() {
        let firstKeyDetail = KeyDetails(
            public: "public1",
            private: "private1",
            isFullyDecrypted: false,
            isFullyEncrypted: false,
            usableForEncryption: true,
            usableForSigning: true,
            ids: [
                KeyId(
                    longid: "longid",
                    fingerprint: "SAMEFINGERPRINT"
                )
            ],
            created: 0,
            lastModified: nil,
            expiration: nil,
            users: [],
            algo: nil,
            revoked: false
        )
        let secondKeyDetail = KeyDetails(
            public: "public2",
            private: "private2",
            isFullyDecrypted: false,
            isFullyEncrypted: false,
            usableForEncryption: true,
            usableForSigning: true,
            ids: [
                KeyId(
                    longid: "longid2",
                    fingerprint: "SAMEFINGERPRINT"
                )
            ],
            created: 0,
            lastModified: 5000,
            expiration: nil,
            users: [],
            algo: nil,
            revoked: false
        )

        let given: [KeyDetails] = [
            firstKeyDetail,
            secondKeyDetail
        ]

        let result = given.getUniqueByFingerprintByPreferingLatestLastModified()

        XCTAssertEqual(
            result.count,
            1,
            "If the [KeyDetails] contains two keys with the same fingerprint, only one should be added"
        )
        XCTAssertEqual(result[0].public, "public2")
    }

    func test_key_ids_with_same_fingerprint() {
        let key1 = KeyId(
            longid: "longid1",
            fingerprint: "SAMEFINGERPRINT"
        )
        let key2 = KeyId(
            longid: "longid2",
            fingerprint: "SAMEFINGERPRINT"
        )
        let keys = [key1, key2]

        let result = keys.unique()

        XCTAssertEqual(result.count, 1)
    }
}
