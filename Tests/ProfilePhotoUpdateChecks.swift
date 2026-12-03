import Foundation

@main struct ProfilePhotoUpdateChecks {
    @MainActor static func main() async {
        var count = 0
        func check(_ value: @autoclosure () -> Bool, _ label: String) {
            precondition(value(), label); count += 1
        }
        let photo = Data([1, 2, 3]), replacement = Data([4, 5, 6])
        let model = ProfilePhotoUpdate()
        var events: [String] = []
        let success = await model.perform(.upload(photo), isCurrent: { true }, save: { action in
            check(action == .upload(photo), "original prepared photo reaches the existing save boundary")
            events.append("saved"); return true
        }, refresh: { events.append("refreshed") })
        check(success == .succeeded && events == ["saved", "refreshed"], "success follows persistence and shared-profile refresh")
        check(!model.isUpdating && model.pendingAction == nil, "successful photo clears retry data and busy state")

        events = []
        let failure = await model.perform(.upload(photo), isCurrent: { true }, save: { _ in
            events.append("failed"); return false
        }, refresh: { events.append("unexpected refresh") })
        check(failure == .failed && events == ["failed"], "upload or profile-confirmation failure cannot report successful dismissal")
        check(model.pendingAction == .upload(photo) && !model.isUpdating, "failure retains the selected photo for retry")
        let retry = await model.perform(model.pendingAction!, isCurrent: { true }, save: { action in
            check(action == .upload(photo), "retry does not require reselecting an image")
            return true
        }, refresh: {})
        check(retry == .succeeded && model.pendingAction == nil, "retry can finish the same pending photo")

        var pendingSave: CheckedContinuation<Bool, Never>?
        var saves = 0, refreshes = 0
        let inFlight = Task {
            await model.perform(.upload(photo), isCurrent: { true }, save: { _ in
                saves += 1
                return await withCheckedContinuation { pendingSave = $0 }
            }, refresh: { refreshes += 1 })
        }
        while pendingSave == nil { await Task.yield() }
        check(model.isUpdating && model.pendingAction == .upload(photo), "actual in-flight save drives pending UI")
        let duplicate = await model.perform(.upload(replacement), isCurrent: { true }, save: { _ in
            saves += 1; return true
        }, refresh: { refreshes += 1 })
        check(duplicate == .ignored && saves == 1 && model.pendingAction == .upload(photo), "duplicate submissions cannot replace a live operation or save twice")
        pendingSave!.resume(returning: true)
        let completed = await inFlight.value
        check(completed == .succeeded && refreshes == 1, "only the active operation produces one successful completion")

        var pendingRefresh: CheckedContinuation<Void, Never>?
        let refreshing = Task {
            await model.perform(.upload(photo), isCurrent: { true }, save: { _ in true }, refresh: {
                await withCheckedContinuation { pendingRefresh = $0 }
            })
        }
        while pendingRefresh == nil { await Task.yield() }
        check(model.isUpdating && model.pendingAction != nil, "editor stays busy until shared-avatar displays finish refreshing")
        pendingRefresh!.resume()
        let refreshed = await refreshing.value
        check(refreshed == .succeeded && !model.isUpdating, "refresh completion releases the success path")

        var current = false
        let staleStart = await model.perform(.upload(photo), isCurrent: { current }, save: { _ in
            preconditionFailure("stale editor must not save")
        }, refresh: {})
        check(staleStart == .ignored && !model.isUpdating, "stale account/editor cannot begin")
        current = true; pendingSave = nil
        let switched = Task {
            await model.perform(.upload(photo), isCurrent: { current }, save: { _ in
                await withCheckedContinuation { pendingSave = $0 }
            }, refresh: { preconditionFailure("new account must not refresh from old photo") })
        }
        while pendingSave == nil { await Task.yield() }
        current = false; pendingSave!.resume(returning: true)
        let staleResult = await switched.value
        check(staleResult == .ignored && !model.isUpdating, "account/editor changes reject late successful replies")
        model.reset()
        check(model.pendingAction == nil && !model.isUpdating, "scope reset clears sensitive prepared photo data")

        var oldSave: CheckedContinuation<Bool, Never>?, newSave: CheckedContinuation<Bool, Never>?
        let old = Task {
            await model.perform(.upload(photo), isCurrent: { true }, save: { _ in
                await withCheckedContinuation { oldSave = $0 }
            }, refresh: { preconditionFailure("reset operation must not refresh") })
        }
        while oldSave == nil { await Task.yield() }
        model.reset()
        let new = Task {
            await model.perform(.upload(replacement), isCurrent: { true }, save: { _ in
                await withCheckedContinuation { newSave = $0 }
            }, refresh: {})
        }
        while newSave == nil { await Task.yield() }
        oldSave!.resume(returning: true)
        let resetResult = await old.value
        check(resetResult == .ignored && model.isUpdating && model.pendingAction == .upload(replacement),
              "old completion cannot clear or dismiss a newer editor operation")
        newSave!.resume(returning: false)
        let newFailure = await new.value
        check(newFailure == .failed && !model.isUpdating && model.pendingAction == .upload(replacement), "new failure keeps its own retry photo")
        model.reset(); pendingSave = nil
        let cancelled = Task {
            await model.perform(.upload(photo), isCurrent: { true }, save: { _ in
                await withCheckedContinuation { pendingSave = $0 }
            }, refresh: { preconditionFailure("cancelled task cannot refresh") })
        }
        while pendingSave == nil { await Task.yield() }
        cancelled.cancel(); pendingSave!.resume(returning: true)
        let cancelledResult = await cancelled.value
        check(cancelledResult == .ignored && !model.isUpdating, "task cancellation never reports success")
        model.reset()
        let removal = await model.perform(.remove, isCurrent: { true }, save: { action in
            check(action == .remove, "remove uses the existing removal action without a duplicate image upload")
            return true
        }, refresh: {})
        check(removal == .succeeded && model.pendingAction == nil, "removal shares verified completion handling")

        let canonical = URL(string: "https://example.test/avatars/user/profile.jpg?download=1&v=old")!
        let first = ProfileAvatarCache.freshURL(canonical), second = ProfileAvatarCache.freshURL(canonical)
        check(first != second, "consecutive same-second updates get different cache identities")
        let parts = URLComponents(url: first, resolvingAgainstBaseURL: false)!
        check(parts.scheme == canonical.scheme && parts.host == canonical.host && parts.path == canonical.path,
              "cache refresh does not change the protected storage object")
        check(parts.queryItems?.filter { $0.name == "v" }.count == 1 && parts.queryItems?.contains(URLQueryItem(name: "download", value: "1")) == true,
              "cache version replaces only the existing version and preserves other URL parameters")
        print("Passed \(count) profile-photo operation, retained retry, serialized completion, stale editor/account, reset/cancellation and avatar-cache checks")
    }
}
