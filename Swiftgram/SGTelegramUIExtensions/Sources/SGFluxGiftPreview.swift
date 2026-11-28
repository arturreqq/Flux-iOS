import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import PresentationDataUtils
import AccountContext
import ChatControllerInteraction
import ChatPresentationInterfaceState
import SGStrings

private func fluxInsertLocalMessage(
    context: AccountContext,
    peerId: EnginePeer.Id,
    threadId: Int64?,
    text: String,
    media: [Media]
) {
    let storeMessage = StoreMessage(
        peerId: peerId,
        namespace: Namespaces.Message.Local,
        customStableId: nil,
        globallyUniqueId: Int64.random(in: Int64.min ... Int64.max),
        groupingKey: nil,
        threadId: threadId,
        timestamp: Int32(Date().timeIntervalSince1970),
        flags: [],
        tags: [],
        globalTags: [],
        localTags: [],
        forwardInfo: nil,
        authorId: context.account.peerId,
        text: text,
        attributes: [],
        media: media
    )
    let _ = context.account.postbox.transaction { transaction in
        let _ = transaction.addMessages([storeMessage], location: .Random)
    }.start()
}

private func fluxMakeUniquePreviewGift(
    from genericGift: StarGift.Gift,
    peerId: EnginePeer.Id,
    senderId: EnginePeer.Id,
    noticeText: String
) -> StarGift.UniqueGift {
    let baseTitle = genericGift.title?.isEmpty == false ? genericGift.title! : "Flux Collectible"
    let slugBase = baseTitle.lowercased().replacingOccurrences(of: " ", with: "")
    let number = Int32.random(in: 100 ... 9999)
    let attributes: [StarGift.UniqueGift.Attribute] = [
        .model(name: baseTitle, file: genericGift.file, rarity: .rare, crafted: false),
        .pattern(name: "Flux Pattern", file: genericGift.file, rarity: .uncommon),
        .backdrop(
            name: "Flux Blue",
            id: 1,
            innerColor: 0x2966B3,
            outerColor: 0x194178,
            patternColor: 0xFFFFFF,
            textColor: 0x8CC8FF,
            rarity: .rare
        ),
        .originalInfo(
            senderPeerId: senderId,
            recipientPeerId: peerId,
            date: Int32(Date().timeIntervalSince1970),
            text: noticeText,
            entities: nil
        )
    ]
    return StarGift.UniqueGift(
        id: Int64.random(in: 100000 ... 9999999),
        giftId: genericGift.id,
        title: baseTitle,
        number: number,
        slug: "\(slugBase)-\(number)",
        owner: .peerId(peerId),
        attributes: attributes,
        availability: StarGift.UniqueGift.Availability(issued: number, total: 10000),
        giftAddress: nil,
        resellAmounts: nil,
        resellForTonOnly: false,
        releasedBy: nil,
        valueAmount: nil,
        valueCurrency: nil,
        valueUsdAmount: nil,
        flags: [],
        themePeerId: nil,
        peerColor: nil,
        hostPeerId: nil,
        minOfferStars: nil,
        craftChancePermille: nil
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

        if let firstGeneric = genericGifts.first {
            items.append(ActionSheetButtonItem(
                title: "\(i18n("Flux.GiftPreview.UniqueNFT", lang)) — \(firstGeneric.title ?? "NFT")",
                color: .accent,
                action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    let uniqueGift = fluxMakeUniquePreviewGift(
                        from: firstGeneric,
                        peerId: peerId,
                        senderId: senderId,
                        noticeText: noticeText
                    )
                    let mediaAction = TelegramMediaAction(action: .starGiftUnique(
                        gift: .unique(uniqueGift),
                        isUpgrade: false,
                        isTransferred: true,
                        savedToProfile: false,
                        canExportDate: nil,
                        transferStars: nil,
                        isRefunded: false,
                        isPrepaidUpgrade: false,
                        peerId: peerId,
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
                        text: noticeText,
                        entities: nil,
                        nameHidden: false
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

    controllerInteraction.navigationController()?.present(alertController, animated: true)
}
