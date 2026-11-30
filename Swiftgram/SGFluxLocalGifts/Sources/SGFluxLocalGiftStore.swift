import Foundation
import TelegramCore
import Postbox
import AccountContext

public enum SGFluxLocalGiftStore {
    public static let didChangeNotification = Notification.Name("Flux.LocalProfileGiftsDidChange")
    private static let keyPrefix = "flux.localProfileGifts.v1."

    private static func key(peerId: EnginePeer.Id) -> String {
        return self.keyPrefix + String(peerId.toInt64())
    }

    public static func gifts(peerId: EnginePeer.Id) -> [ProfileGiftsContext.State.StarGift] {
        guard let data = UserDefaults.standard.data(forKey: self.key(peerId: peerId)),
              let gifts = try? JSONDecoder().decode([ProfileGiftsContext.State.StarGift].self, from: data) else {
            return []
        }
        return gifts
    }

    public static func contains(peerId: EnginePeer.Id, slug: String) -> Bool {
        return self.gifts(peerId: peerId).contains { gift in
            if case let .unique(uniqueGift) = gift.gift {
                return uniqueGift.slug == slug
            }
            return false
        }
    }

    @discardableResult
    public static func add(uniqueGift: StarGift.UniqueGift, peerId: EnginePeer.Id) -> ProfileGiftsContext.State.StarGift? {
        // Keep the catalog identity and collectible attributes, while preventing a local preview
        // from exposing resale actions that would make a real request.
        let previewGift = uniqueGift.withResellAmounts(nil).withResellForTonOnly(false)
        let profileGift = ProfileGiftsContext.State.StarGift(
            gift: .unique(previewGift),
            reference: .slug(slug: previewGift.slug),
            fromPeer: nil,
            date: Int32(Date().timeIntervalSince1970),
            text: "Local preview • Visible only in this client",
            entities: nil,
            nameHidden: false,
            savedToProfile: true,
            pinnedToTop: false,
            convertStars: nil,
            canUpgrade: false,
            canExportDate: nil,
            upgradeStars: nil,
            transferStars: nil,
            canTransferDate: nil,
            canResaleDate: nil,
            collectionIds: nil,
            prepaidUpgradeHash: nil,
            upgradeSeparate: false,
            dropOriginalDetailsStars: nil,
            number: previewGift.number,
            isRefunded: false,
            canCraftAt: nil
        )

        var gifts = self.gifts(peerId: peerId)
        gifts.removeAll { existing in
            if case let .unique(existingGift) = existing.gift {
                return existingGift.slug == uniqueGift.slug
            }
            return false
        }
        gifts.insert(profileGift, at: 0)
        guard let data = try? JSONEncoder().encode(gifts) else {
            return nil
        }
        UserDefaults.standard.set(data, forKey: self.key(peerId: peerId))
        NotificationCenter.default.post(name: self.didChangeNotification, object: peerId.toInt64())
        return profileGift
    }

    public static func remove(peerId: EnginePeer.Id, slug: String) {
        var gifts = self.gifts(peerId: peerId)
        gifts.removeAll { gift in
            if case let .unique(uniqueGift) = gift.gift {
                return uniqueGift.slug == slug
            }
            return false
        }
        if let data = try? JSONEncoder().encode(gifts) {
            UserDefaults.standard.set(data, forKey: self.key(peerId: peerId))
        }
        NotificationCenter.default.post(name: self.didChangeNotification, object: peerId.toInt64())
    }
}

public func fluxAddLocalUniqueGiftToProfile(_ gift: StarGift.UniqueGift, context: AccountContext) -> Bool {
    guard let localGift = SGFluxLocalGiftStore.add(uniqueGift: gift, peerId: context.account.peerId) else {
        return false
    }
    let profileGifts = ProfileGiftsContext(account: context.account, peerId: context.account.peerId)
    profileGifts.insertStarGifts(gifts: [localGift])
    return true
}
