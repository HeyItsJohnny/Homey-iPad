import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

@main struct FamilyMembersChecks {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ value: @autoclosure () throws -> Bool, _ label: String) { precondition(try! value(), label); checks += 1 }
        func json(_ value: Any) -> Data { try! JSONSerialization.data(withJSONObject: value) }
        let home = UUID(), actor = UUID(), child = UUID(), sibling = UUID(), otherAdult = UUID()
        for (width, columns) in [(1072.0, 3), (842, 3), (788, 3), (787, 2), (652, 2), (520, 2), (519, 1), (320, 1), (0, 1)] {
            let layout = ChoresMemberCardLayout(availableWidth: width)
            check(layout.visibleCount == columns, "carousel uses container width and readable column breakpoints")
            check(abs(layout.cardWidth * CGFloat(columns) + ChoresMemberCardLayout.spacing * CGFloat(columns - 1) - width) < 0.001, "whole cards and gaps exactly fill the viewport")
        }
        let wide = ChoresMemberCardLayout(availableWidth: 1072)
        for count in 1...6 {
            let contentWidth = CGFloat(count) * wide.cardWidth + CGFloat(count - 1) * ChoresMemberCardLayout.spacing
            check(count <= 3 ? contentWidth <= 1072.001 : contentWidth > 1072, "one through three retain one-third sizing; four through six scroll")
        }
        check(ChoresMemberCardLayout(availableWidth: 842, minimumCardWidth: 320).visibleCount == 2, "accessibility text gets wider cards")
        let oldIDs = [actor, child, sibling, otherAdult]
        check(ChoresMemberCardLayout.retainedMemberID(child, previous: oldIDs, updated: oldIDs + [UUID()]) == child, "member addition retains horizontal position")
        check(ChoresMemberCardLayout.retainedMemberID(child, previous: oldIDs, updated: oldIDs.reversed()) == child, "member reorder retains stable identity")
        check(ChoresMemberCardLayout.retainedMemberID(child, previous: oldIDs, updated: [actor, sibling, otherAdult]) == sibling, "removed visible member advances to its neighbor")
        check(ChoresMemberCardLayout.retainedMemberID(otherAdult, previous: oldIDs, updated: [actor, child]) == child, "removed final cards clamp to remaining member")
        check(ChoresMemberCardLayout.retainedMemberID(child, previous: oldIDs, updated: []) == nil, "empty roster clears scroll target")
        check(ChoresMemberCardLayout.retainedMemberID(nil, previous: [], updated: oldIDs) == nil, "initial roster keeps native leading position")
        check(FamilyMemberPhoto.preview(Data(repeating: 0, count: 16385)) == nil, "oversized private image denied")
        check(FamilyMemberPhoto.preview(Data([0xff, 0xd8, 0xff, 0])) == nil, "corrupt JPEG fallback")
        let color = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: color, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let raw = NSMutableData(), destination = CGImageDestinationCreateWithData(raw, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil); check(CGImageDestinationFinalize(destination), "synthetic JPEG creation")
        let jpeg = try FamilyMemberPhoto.thumbnail(raw as Data)
        check(jpeg.count <= 16384 && FamilyMemberPhoto.preview(jpeg) != nil, "actual bounded private JPEG thumbnail downsampling")

        func record(auth: UUID?) throws -> FamilyMemberRecord {
            try JSONDecoder().decode(FamilyMemberRecord.self, from: json(["id": child.uuidString, "membership_id": sibling.uuidString, "home_id": home.uuidString,
                "role": "member", "display_name": "First Child", "auth_user_id": auth?.uuidString as Any? ?? NSNull(), "login_connected": auth != nil, "revision": 1]))
        }
        let before = try record(auth: nil), after = try record(auth: actor)
        try before.validate(homeID: home); try after.validate(homeID: home)
        check(before.id == after.id && before.membershipID == after.membershipID, "later account connection preserves permanent identity")
        check(!before.display(currentUserID: actor).isCurrentUser && after.display(currentUserID: actor).isCurrentUser, "self mapping uses optional Auth link")
        check(after.display(currentUserID: actor).userId == child && after.authUserID == actor && child != actor, "beneficiary distinct from authenticated parent")
        let save = SaveFamilyMemberParameters(homeID: home, memberID: nil, requestID: UUID(), revision: nil, firstName: "Child", lastName: "", displayName: "", avatarBase64: nil)
        let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(save)) as! [String: Any]
        check(payload["requested_member_id"] is NSNull && payload["requested_revision"] is NSNull && payload["requested_avatar_base64"] is NSNull, "exact explicit nullable save contract")
        print("PASS: \(checks) family identity, avatar and carousel checks")
    }
}
