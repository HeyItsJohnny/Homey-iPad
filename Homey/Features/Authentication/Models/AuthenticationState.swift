enum AuthenticationState {
    case loading
    case unauthenticated
    case emailVerificationRequired
    case profileInitializationRequired
    case restrictedUnavailable
    case authenticated
}
