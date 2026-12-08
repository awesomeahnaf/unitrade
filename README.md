# UniTrade (Flutter + Firebase)

Campus marketplace for university students. Prices in BDT (৳).
Auth, profile, listings with photos, browse/search/filters, wishlist, sold status,
in-app chat with price bargaining, map-based pickup spots, a payment/checkout flow
(bKash, Nagad, card, cash at pickup), reports, and an admin panel.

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

On first launch with an empty database the app seeds demo sellers, buyers and 9 products
(`lib/services/seed_service.dart`, images in `assets/demo/`).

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

## Chat and bargaining
`chats/{productId}_{buyerId}` with a `messages` subcollection (real time via Firestore snapshots).
Message types: text, offer, location, system. A buyer offers, the seller accepts / declines / counters;
a price the seller commits to becomes the checkout price. The chat stays open until the order is
`completed`, which needs BOTH `buyerReceived` (buyer has the item) and `sellerPaid` (seller has the money).

## Maps
`flutter_map` with OpenStreetMap tiles (no API key). Pickup spots are stored as name + lat/lng on the
listing (seller's suggestion) and on the order (final spot). Campus start positions in
`lib/screens/map_screens.dart` (`_campusCenter`) are approximate; adjust as needed.

## Admin (fixed account, no setup)
Register once in the app with **admin@unitrade.app** (any password of 6+ characters). That account is
the admin and sees an Admin panel button in Profile. The email is checked in `lib/models.dart` and in
`firestore.rules`; change both together if you want a different one. Firebase only allows an email once,
so register it before anyone else can.
Admin panel: reports (view the chat, remove listing/user, resolve), users (remove / restore) and tools
(delete sold listings, reload/remove demo data, clear orders and chats, clear the marketplace).
"Remove user" suspends the account and deletes their listings; deleting the Firebase Auth login itself
needs the console or a Cloud Function.

## Remove sold products
A dashboard button that hides sold products from your own dashboard (`hidden/{uid}/items`). Nothing is
deleted, so deals in progress and their chats are unaffected.

## Notes
- Publish the rules: Firebase console > Firestore Database > Rules, paste `firestore.rules`, Publish (works on the free plan; or `firebase deploy --only firestore:rules`). They contain `demo_` clauses that let
  the first user seed demo data; delete those clauses for a production launch.
- Prices are trusted from the client (as before). For production, move order creation and the
  agreed-price check into Cloud Functions.
- Photos are resized to <= 900px JPEG (<= ~380 KB) and stored in the listing document.
