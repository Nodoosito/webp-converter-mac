# App Review : réponse et notes

Réponse à la demande d'informations du 8 décembre 2026 (Guideline 2.1, « Information Needed »).
Le même texte va dans App Store Connect › App Review Information › Notes, pour les soumissions suivantes.
La vidéo est jointe à la réponse, dans le Centre de résolution.

---

Hello,

Thank you for reviewing Orlo. Here is the requested information. The screen recording is attached to this reply.

1. Screen recording
The attached recording was captured on a Mac running macOS 27. It starts with launching the app and shows the typical flow: adding images, choosing the output folder, adjusting export settings, converting, checking the before/after comparison and finding the converted files in Finder. Orlo has no account creation, no login, no user-generated content shared with other users, and no paid content.

2. Purpose and target audience
Orlo is a native macOS utility that converts images to WebP in batches, entirely offline. WebP files are usually much smaller than PNG or JPEG at a similar visual quality, so websites load faster.
- Web developers and designers use it to prepare lighter images for websites: resizing, sRGB conversion, metadata removal and srcset-ready file names.
- Photographers use it to export and share their photos, including RAW files, while controlling the color profile, the metadata kept (for example removing GPS location), output sharpening and a watermark.
The value: instead of command-line tools or online services that upload the files, Orlo does the job locally in a few clicks. It estimates the WebP size before converting and offers a before/after comparison so users can check the quality before publishing.

3. How to use the main features
No account, login or setup is required. Any image on the Mac can be used as a sample file, for example the JPEG wallpapers in /Library/Desktop Pictures.
1. Launch Orlo. On the very first launch, choose the interface language (English or Français).
2. Click "Add files" in the toolbar, use File › Add Files…, or drag images into the window. Supported formats: JPEG, PNG, HEIC, TIFF and the RAW formats supported by macOS.
3. In the "Export settings" inspector on the right, open the "Output folder" menu (it reads "No folder selected" at first), click "Choose" and select a folder. The Convert button stays disabled until an output folder is chosen: the app is sandboxed and only writes where the user allows it.
4. Optionally adjust quality, resizing, color profile, metadata, sharpening, watermark and file naming. Presets such as "Web Banner" apply several settings at once.
5. Click "Convert" in the toolbar. The .webp files are written to the output folder. Existing files are never overwritten.
6. Select a converted file in the list and drag the slider to compare the original and the WebP. Right-click a file and choose "Show in Finder" to reveal it.

4. External services
None. Orlo makes no network connections and uses no third-party services: no accounts, analytics, advertising, payment or AI services. Images are processed on the Mac with Apple frameworks (ImageIO, Core Image) and the open-source libwebp library by Google (BSD license), which is bundled in the app. The Settings window only contains links to our support and privacy pages, which open in the user's web browser.

5. Regional differences
None. The app works the same way in all regions. The interface is available in English and French.

6. Regulated industry or protected material
Not applicable. Orlo does not operate in a regulated industry and does not include third-party protected content; users convert their own images.

7. In-App Purchases
None. Orlo has no In-App Purchases.

Best regards,
Lucas Minelli, Nodoo Studio
