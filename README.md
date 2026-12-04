# UniTrade (Flutter + Firebase)

Campus marketplace for university students. Prices in BDT (৳).
Auth, profile, listings with photos, browse/search/filters, wishlist, sold status,
contact seller, and a payment/checkout flow (bKash, Nagad, card, cash at pickup).

## Setup
1. Install Flutter (3.22+) and the Firebase CLI, then in an empty folder run:
   `flutter create --platforms=android --project-name unitrade .`
2. Copy this project's `lib/`, `pubspec.yaml`, `firestore.rules` and `storage.rules` over the generated files.
3. In the Firebase console create a project and enable:
   - Authentication -> Email/Password
   - Firestore Database
   - Storage
4. Run `dart pub global activate flutterfire_cli` then `flutterfire configure`.
   This overwrites `lib/firebase_options.dart` and adds `google-services.json`.
5. In `android/app/build.gradle(.kts)` set `minSdk` to 23 or higher.
6. Deploy the rules: `firebase deploy --only firestore:rules,storage`
7. `flutter pub get && flutter run`

## Firestore layout
- `users/{uid}`: name, email, university
- `products/{id}`: title, description, price, category, condition, imageUrl, sellerId, sellerName, sellerEmail, sold, buyerId, createdAt
- `wishlists/{uid}/items/{productId}`
- `orders/{id}`: buyerId, sellerId, productId, title, price, method, pickup, status, reference, createdAt

## Payments
`lib/services/payment_service.dart` uses a `MockGateway`: no money moves, and a card
ending in 0000 simulates a decline. Checkout reserves the item in a Firestore
transaction (so two buyers cannot pay for it), charges, then marks the order paid.
A failed charge releases the item. To go live, implement `PaymentGateway` against
SSLCommerz or the bKash Payment Gateway, and call it from a Cloud Function.
The app must never hold gateway secret keys.
