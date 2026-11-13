# Crave iOS Setup and Build

## Requirements

- Xcode with the repository's current iOS SDK support.
- Swift Package Manager access for Supabase Swift and Razorpay Checkout.
- A `Secrets.swift` file based on `Crave_IOS/Core/Config/Secrets.example.swift`.
- A configured Supabase project using the same schema/RPCs as Android.

`Secrets.swift` is intentionally gitignored. Never commit Supabase service-role
keys, Razorpay secrets, test credentials, or session tokens.

## Build

```text
xcodebuild build -project Crave_IOS.xcodeproj -scheme Crave_IOS \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

## Test

```text
xcodebuild test -project Crave_IOS.xcodeproj -scheme Crave_IOS \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:Crave_IOSTests CODE_SIGNING_ALLOWED=NO
```

The app requires camera permission for vendor QR scanning. Live checkout and
payment verification additionally require a valid authenticated account,
deployed Edge Functions, and Razorpay configuration.
