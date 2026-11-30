import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import PresentationDataUtils
import AccountContext
import SGFluxLocalGifts
import ChatControllerInteraction
import ChatPresentationInterfaceState
import SGStrings

private func fluxInsertLocalMessage(
    context: AccountContext,
    peerId: EnginePeer.Id,
    threadId: Int64?,
    text: String,
    media: [Media],
    authorId: EnginePeer.Id? = nil,
    flags: StoreMessageFlags = [],
    removeMessageIds: [MessageId] = []
) {
    let storeMessage = StoreMessage(
        peerId: peerId,
        namespace: Namespaces.Message.Local,
        customStableId: nil,
        globallyUniqueId: Int64.random(in: Int64.min ... Int64.max),
        groupingKey: nil,
        threadId: threadId,
        timestamp: Int32(Date().timeIntervalSince1970),
        flags: flags,
        tags: [],
        globalTags: [],
        localTags: [],
        forwardInfo: nil,
        authorId: authorId ?? context.account.peerId,
        text: text,
        attributes: [],
        media: media
    )
    let _ = context.account.postbox.transaction { transaction in
        if !removeMessageIds.isEmpty {
            transaction.deleteMessages(removeMessageIds, forEachMedia: nil)
        }
        let _ = transaction.addMessages([storeMessage], location: .Random)
    }.start()
}

func fluxParseGiftCommand(_ text: String) -> String? {
    let expression = try? NSRegularExpression(pattern: "^\\s*\\.gift(?:@[A-Za-z0-9_]+)?\\s+([A-Za-z0-9][A-Za-z0-9-]*)\\s*$", options: [.caseInsensitive])
    let range = NSRange(text.startIndex..., in: text)
    guard let match = expression?.firstMatch(in: text, options: [], range: range),
          let slugRange = Range(match.range(at: 1), in: text) else {
        return nil
    }
    return String(text[slugRange]).lowercased()
}


func fluxInsertLocalGiftCommandResult(context: AccountContext, command: EngineRawMessage, gift: StarGift.UniqueGift?) {
    guard let senderId = command.author?.id else {
        return
    }
    fluxMarkGiftCommandHidden(context: context, messageId: command.id)
    if let gift {
        let notice = i18n("Flux.Preview.LocalNotice", context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode)
        let mediaAction = TelegramMediaAction(action: .starGiftUnique(
            gift: .unique(gift.withResellAmounts(nil).withResellForTonOnly(false)),
            isUpgrade: false,
            isTransferred: true,
            savedToProfile: false,
            canExportDate: nil,
            transferStars: nil,
            isRefunded: false,
            isPrepaidUpgrade: false,
            peerId: context.account.peerId,
            senderId: senderId,
            savedId: nil,
            resaleAmount: nil,
            canTransferDate: nil,
            canResaleDate: nil,
            dropOriginalDetailsStars: nil,
            assigned: false,
            fromOffer: false,
            canCraftAt: nil,
            isCrafted: false,
            text: notice,
            entities: nil,
            nameHidden: false
        ))
        fluxInsertLocalMessage(
            context: context,
            peerId: command.id.peerId,
            threadId: command.threadId,
            text: "",
            media: [mediaAction],
            authorId: senderId,
            flags: senderId == context.account.peerId ? [] : [.Incoming],
            removeMessageIds: [command.id]
        )
    } else {
        let lang = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        let slug = fluxParseGiftCommand(command.text) ?? ""
        fluxInsertLocalMessage(
            context: context,
            peerId: command.id.peerId,
            threadId: command.threadId,
            text: i18n("Flux.GiftPreview.NotFound", lang).replacingOccurrences(of: "%@", with: slug),
            media: [],
            removeMessageIds: [command.id]
        )
    }
}

func fluxInsertLocalGiftCommandFailure(context: AccountContext, command: EngineRawMessage, text: String) {
    fluxMarkGiftCommandHidden(context: context, messageId: command.id)
    fluxInsertLocalMessage(
        context: context,
        peerId: command.id.peerId,
        threadId: command.threadId,
        text: text,
        media: [],
        removeMessageIds: [command.id]
    )
}

func fluxPresentVisualGiftSheet(
    controllerInteraction: ChatControllerInteraction,
    chatPresentationInterfaceState: ChatPresentationInterfaceState,
    message: EngineRawMessage,
    context: AccountContext
) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let lang = chatPresentationInterfaceState.strings.baseLanguageCode
    let noticeText = i18n("Flux.Preview.LocalNotice", lang)
    let peerId = message.id.peerId
    let threadId = message.threadId
    let senderId = context.account.peerId

    let _ = (context.engine.payments.cachedStarGifts()
    |> take(1)
    |> deliverOnMainQueue).start(next: { cachedGifts in
        let genericGifts: [StarGift.Gift] = (cachedGifts ?? []).compactMap { gift in
            if case let .generic(genericGift) = gift {
                return genericGift
            }
            return nil
        }

        let actionSheet = ActionSheetController(presentationData: presentationData)
        var items: [ActionSheetItem] = []

        items.append(ActionSheetTextItem(title: "\(i18n("Flux.GiftPreview.Title", lang))\n\(noticeText)"))

        if !genericGifts.isEmpty {
            for gift in genericGifts.prefix(3) {
                let giftTitle = gift.title?.isEmpty == false ? gift.title! : "Star Gift"
                items.append(ActionSheetButtonItem(
                    title: "\(giftTitle) (\(gift.price) ★)",
                    color: .accent,
                    action: { [weak actionSheet] in
                        actionSheet?.dismissAnimated()
                        let mediaAction = TelegramMediaAction(action: .starGift(
                            gift: .generic(gift),
                            convertStars: gift.convertStars,
                            text: noticeText,
                            entities: nil,
                            nameHidden: false,
                            savedToProfile: false,
                            converted: false,
                            upgraded: false,
                            canUpgrade: gift.upgradeStars != nil,
                            upgradeStars: gift.upgradeStars,
                            isRefunded: false,
                            isPrepaidUpgrade: false,
                            upgradeMessageId: nil,
                            peerId: peerId,
                            senderId: senderId,
                            savedId: nil,
                            prepaidUpgradeHash: nil,
                            giftMessageId: nil,
                            upgradeSeparate: false,
                            isAuctionAcquired: false,
                            toPeerId: peerId,
                            number: nil
                        ))
                        fluxInsertLocalMessage(
                            context: context,
                            peerId: peerId,
                            threadId: threadId,
                            text: "",
                            media: [mediaAction]
                        )
                    }
                ))
            }
        } else {
            items.append(ActionSheetTextItem(title: i18n("Flux.GiftPreview.NoCache", lang)))
        }

        for starsCount in [Int64(50), Int64(100)] {
            let key = starsCount == 50 ? "Flux.GiftPreview.Stars50" : "Flux.GiftPreview.Stars100"
            items.append(ActionSheetButtonItem(
                title: i18n(key, lang),
                color: .accent,
                action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    let mediaAction = TelegramMediaAction(action: .giftStars(
                        currency: "XTR",
                        amount: starsCount,
                        count: starsCount,
                        cryptoCurrency: nil,
                        cryptoAmount: nil,
                        transactionId: nil
                    ))
                    fluxInsertLocalMessage(
                        context: context,
                        peerId: peerId,
                        threadId: threadId,
                        text: "",
                        media: [mediaAction]
                    )
                }
            ))
        }

        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        controllerInteraction.presentController(actionSheet, nil)
    })
}

func fluxPresentMessageEditor(
    controllerInteraction: ChatControllerInteraction,
    chatPresentationInterfaceState: ChatPresentationInterfaceState,
    message: EngineRawMessage,
    context: AccountContext
) {
    let lang = chatPresentationInterfaceState.strings.baseLanguageCode
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let title = i18n("Flux.Editor.Title", lang)
    let notice = i18n("Flux.Preview.LocalNotice", lang)

    let alertController = UIAlertController(title: title, message: notice, preferredStyle: .alert)
    alertController.addTextField { textField in
        textField.text = message.text
        textField.placeholder = notice
    }
    alertController.addAction(UIAlertAction(title: presentationData.strings.Common_Cancel, style: .cancel))
    alertController.addAction(UIAlertAction(title: i18n("Flux.Editor.Save", lang), style: .default, handler: { _ in
        let editedText = alertController.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !editedText.isEmpty else {
            return
        }
        let body = "[\(title)]\n\(editedText)"
        fluxInsertLocalMessage(
            context: context,
            peerId: message.id.peerId,
            threadId: message.threadId,
            text: body,
            media: []
        )
    }))

    guard let navigationController = controllerInteraction.navigationController(),
          let presenter = navigationController.topViewController,
          presenter.viewIfLoaded?.window != nil,
          !presenter.isBeingPresented,
          !presenter.isBeingDismissed,
          presenter.presentedViewController == nil else {
        return
    }
    presenter.present(alertController, animated: true)
}
