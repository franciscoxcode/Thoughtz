# Thoughtz

Thoughtz is a dual-platform SwiftUI app (macOS + iOS) for therapists to capture patients, thoughts, and subthoughts. The app keeps both platforms in sync through the user's private iCloud database using CloudKit.

## Features
- SwiftUI interfaces tailored for macOS (`Thoughtz` target) and iOS (`Thoughtz iOS` target).
- Create and manage patients, thoughts, and categorized subthoughts.
- Reorder thoughts/subthoughts while maintaining consistent ordering via CloudKit.
- Automatic background refresh when the app enters the foreground plus error surfacing for CloudKit issues.

## Requirements
- Xcode 16 (or newer) with Swift 5.10 toolchain.
- macOS Sonoma / iOS 17 SDKs.
- Apple Developer Program account with CloudKit enabled.
- iCloud-signed devices or simulators using the same Apple ID.

## Project Structure
- `Thoughtz/` – Shared SwiftUI code (models, view models, platform-specific views).
- `Thoughtz.xcodeproj` – Contains two targets: `Thoughtz` (macOS) and `Thoughtz iOS` (iOS/iPadOS).
- `Thoughtz/Services/CloudKitRepository.swift` – Data layer that fetches/persists everything to CloudKit.

## Getting Started
1. Clone the repo and open `Thoughtz.xcodeproj` in Xcode.
2. Select the appropriate target (`Thoughtz` for macOS, `Thoughtz iOS` for iOS/iPadOS).
3. In *Signing & Capabilities*, choose your Apple Developer team and ensure:
   - macOS target bundle ID: `com.franciscocasillas.thoughtzmac`.
   - iOS target bundle ID: `com.franciscocasillas.thoughtzios`.
   - Capability **iCloud > CloudKit** is enabled referencing `iCloud.com.franciscocasillas.thoughtz`.
4. Build & run on a device or simulator signed into the same iCloud account.

## CloudKit Setup
Before running, configure the container in the CloudKit Dashboard (https://icloud.developer.apple.com) under the **Development** environment.

### Record Types & Fields
| Record Type | Fields |
| ----------- | ------ |
| `Patient` | `name (String)`, `emoji (String)`, `createdAt (Date/Time)`, `sortIndex (Double)` |
| `Thought` | `text (String)`, `createdAt (Date/Time)`, `isCompleted (Int 64)`, `completedAt (Date/Time, optional)`, `sortIndex (Double)`, `patient (Reference → Patient)` |
| `Subthought` | `text (String)`, `createdAt (Date/Time)`, `isCompleted (Int 64)`, `completedAt (Date/Time, optional)`, `sortIndex (Double)`, `kind (String)`, `thought (Reference → Thought)` |

### Indexes
For each record type add at least the `Record Name` field marked **Queryable**. Optional but recommended: add Queryable indexes on the reference fields (`patient`, `thought`) and Sortable indexes on `sortIndex` if you plan to run filtered queries later.

### Deployment
While iterating you can stay in Development. Once satisfied, use "Deploy Schema Changes" in the CloudKit Dashboard so Production/TestFlight builds share the same schema.

## Sync Behavior
- On app launch and whenever the app becomes active, `ThoughtzViewModel` calls `refreshFromCloud()` to pull the latest data.
- Any mutation (creating/deleting/reordering/toggling) is written to CloudKit immediately via `CloudKitRepository`.
- If a CloudKit operation fails (e.g., missing schema or auth), the UI surfaces the error with an iCloud alert and logs details to the console.

## Contributing / Next Steps
- Surface a manual "Sync" button if needed.
- Implement therapist/patient sharing using CloudKit sharing or a dedicated backend.
- Add unit/UI tests once the data model stabilizes.

Enjoy building!

## Work Log
### 2025-11-20
- Polished the macOS arrange control by replacing the stacked icon/button with a subtle, centered text link so it feels like a lightweight action in the sidebar.
- Simplified the iOS arrange sheet row UI by letting SwiftUI show its built-in drag handle instead of rendering a duplicate icon.
- Reworked the iOS patient ribbon to move the Arrange action outside of the avatar scroll, give it a slim icon+label treatment, and tightened surrounding padding so it lines up with the title and composer.
