# Third-party asset notices

The in-app license page includes Flutter package licenses, the bundled Tajawal
and Roboto Mono OFL notices, the Bootstrap Icons MIT notice, the Apache 2.0
notice used by AndroidX artifacts, and the existing timezone boundary data
attribution.

| Bundled material | Recorded notice or provenance | Status |
| --- | --- | --- |
| Tajawal and Roboto Mono fonts | SIL Open Font License 1.1 notices in `assets/fonts/licenses/`; also registered on the in-app license page. | Attributed |
| Bootstrap SVG icons | MIT notice in `assets/icons/LICENSE-bootstrap-icons.txt`; the `bi-*` icon artwork is from [Bootstrap Icons](https://github.com/twbs/icons). | Attributed |
| Timezone boundary data | ODbL attribution registered by `lib/data/services/timezone_boundary_license.dart`. | Attributed |
| Supplication collection JSON | Texts and chapter titles from the official Arabic Hisn al-Muslim (Dr. Said al-Qahtani) published by the General Presidency for the Affairs of the Grand Mosque and the Prophet's Mosque, https://risala.prh.gov.sa/ar/contents/51; selected by the project owner, who authorised using the original texts. No rights statement appears on the page or in the PDF. Record: `docs/hisn/SOURCE.md`. | Referenced; owner-authorised official source |
| Quran excerpts | No separate Quran text dataset was found; excerpts occur within the Hisn al-Muslim JSON. | Tanzil text, attributed on screen |
| MP3 notification and recitation audio | The repository does not record source, performer rights, or reuse terms for the bundled files. | Owner confirmation needed |
| App icon, back artwork, `qubla.svg`, and custom `back.svg` | No source or license record for these assets is present in the repository. Bootstrap icon notices do not cover these custom assets. | Owner confirmation needed unless original or separately licensed |

The resolved AndroidX artifact POMs that declare a license identify Apache 2.0;
the corresponding [Apache 2.0 notice](https://www.apache.org/licenses/LICENSE-2.0)
is registered on the in-app license page. Gradle verification metadata also
covers current Android artifacts. iOS plugin notices are supplied through
their Flutter package licenses. Google Mobile Ads and User Messaging Platform
SDKs are vendor SDKs rather than open-source dependencies; the [Google Ads
SDK terms](https://developers.google.com/admob/terms) govern the Ads SDK.

Attribution does not establish a license or ownership right. Do not treat the
author identification above as permission to redistribute the exact JSON file.
