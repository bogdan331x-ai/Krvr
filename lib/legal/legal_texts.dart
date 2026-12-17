const String kTermsAndConditionsText = '''
Last updated: December 2026

1. Acceptance of Terms
By creating an account or using the Krvr mobile application, you agree to these Terms & Conditions. If you do not agree, do not use the app.

2. Purpose of the App & Assumption of Risk
Krvr is a ski tracking and alpine telemetry app designed for recreational use. Skiing and snowboarding carry inherent risks, including injury, weather hazards, and changing mountain conditions. Krvr is NOT a safety, rescue, or emergency navigation device. Always follow official resort signage, lift status, and local mountain safety rules.

3. GPS, Telemetry & Map Accuracy
Speed, altitude, vertical drop, route recordings, weather updates, and piste/lift maps (including data from OpenStreetMap and third-party sources) are provided for informational purposes only. GPS signals and map data may be inaccurate, incomplete, or delayed.

4. Accounts & User Conduct
You are responsible for keeping your login credentials secure and providing accurate profile information. You agree not to misuse the app, manipulate telemetry/leaderboard statistics, or harass other users. We may suspend or delete accounts that violate these terms.

5. Social Features & Location Sharing
Krvr includes optional social features such as friends, leaderboards, and live location sharing. You control whether you share your location with friends and understand that sharing location is done at your own choice and risk.

6. Intellectual Property
The Krvr name, design, UI, and software belong to the Krvr developer(s). You keep ownership of the ski sessions and profile content you upload, while granting Krvr permission to store and display it inside the app for your account and social features.

7. Limitation of Liability
Krvr is provided "as is" without warranties of any kind. To the maximum extent permitted by law, we are not liable for any injuries, accidents, data loss, or damages resulting from your use of the app.

8. Changes & Contact
We may update these terms as the app evolves. Continued use of Krvr after updates means you accept the revised terms.
Contact: support@krvr.app
''';

const String kPrivacyPolicyText = '''
Last updated: December 2026

1. Information We Collect
When you use Krvr, we collect:
- Account info: email address, display name, profile photo, and optional birth date/age.
- Activity & location data: GPS coordinates, speed, altitude, distance, vertical drop, and timestamps when you record a ski session or use live location features.
- Preferences & social data: favorite resorts, friends list, and leaderboard stats.

2. How We Use Your Data
We use your data strictly to:
- Authenticate your account and support password resets (via Firebase Authentication).
- Record, sync, and display your ski telemetry, history, and favorite resorts.
- Power optional social features (friends, invites, leaderboard, and location sharing).

3. Location Data & Permissions
Krvr accesses GPS location only to record your ski sessions, show your position on the resort map, and optionally share your live location with approved friends. You can disable location access at any time in your device settings.

4. Data Storage & Third-Party Services
Your account and app data are stored using Google Firebase (Authentication and Cloud Firestore). Maps and resort information may use external tile/data providers (such as OpenStreetMap / weather services). We do not sell your personal data.

5. Data Retention & Account Deletion
You can request deletion of your account and associated personal data at any time from your account settings or by contacting us by email.

6. Your Rights (GDPR / EU)
If you are in the European Union, you have the right to access, correct, export, or delete your personal data, and to withdraw consent for optional data processing.

7. Contact
For privacy questions or data deletion requests, contact: support@krvr.app
''';