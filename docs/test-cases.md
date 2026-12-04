# Test cases

What each feature should do, and what checks it. Run the automated ones with `python3 scripts/test.py`.
UI = a screen test in `Tests/UI`, Unit = a test in `Tests/Unit`, Server = a test in the server repo's `sender/`.
Manual cases are done by hand.

## Setup and security

| ID | Steps | Expected | Checked by |
|----|-------|----------|------------|
| S1 | Open the app for the first time; tap Connect with fields empty | Secure (https) chosen; asks for address, then code | UI `testSetupScreenExplainsAndChecksInput` |
| S2 | Type an `http://` address and tap Connect | Warning; Cancel stays, Connect anyway connects and Home says not secure | UI `testUnsecureConnectionNeedsConnectAnyway` |
| S3 | Enter an address without `http`; other protocols | Treated as https; others refused | Unit `testAddressWithoutSchemeIsSecureUnlessChosen`, `testOtherProtocolsAndEmptyAddressesAreRefused` |
| S4 | Connect, close, reopen | Address and code kept in the Keychain | Unit `testSettingsAreKeptInTheKeychain` |
| S5 | Enter a wrong code repeatedly | Automatic checks pause; after 5 tries blocked for 5 hours | UI `testWrongCodePausesThenBlocks`; Server `test_five_wrong_codes_block_for_five_hours` |
| S6 | Settings > Change address; switch https/http | Code kept; going to http asks first; TLS errors named | UI `testChangingTheAddressAndTheConnectionKind` |

## Home

| ID | Steps | Expected | Checked by |
|----|-------|----------|------------|
| H1 | A tool sends a message with a name and status | A bubble with initials and status | UI `testBubblesUnreadBoxAndAcknowledge` |
| H2 | Tap the unread box | Messages opens | UI `testBubblesUnreadBoxAndAcknowledge` |
| H3 | Look at Computer and Tunnel | Name, state, last check | UI `testServerHealthAndAddressFinder`; Unit `testTunnelHealthReadsPlainly` |
| H4 | Send traffic through the tunnel | Dots move faster with more requests; still with none | Unit `testTrafficLevels`; Server `test_tunnel_traffic_is_counted`; the drawing itself: manual |
| H5 | Tap the calendar on Last checked | Checks of any day in the last 30 | UI `testServerHealthAndAddressFinder`; Unit `testChecksAreKeptByDay`, `testRefreshIsRecorded` |
| H6 | Scroll Home | Nothing runs under the clock | UI `testScrolledHomeStaysClearOfTheClock` |

## Messages

| ID | Steps | Expected | Checked by |
|----|-------|----------|------------|
| M1 | Acknowledge all; swipe one right | Unread dots go | UI `testBubblesUnreadBoxAndAcknowledge`, `testSwipeAcknowledgesOneMessage` |
| M2 | Clear all with unread, then with all read | Warning first, then the ordinary question; Cancel keeps all | UI `testClearAllAsksFirstAndEmptiesTheList` |
| M3 | Swipe left, then Undo | Message goes to Trash and comes back | UI `testDeleteUndoRestoreAndDeleteForever` |
| M4 | Select messages that are not next to each other; Delete | Only those go; unread ones are asked about | UI `testSelectingSeveralMessages`; Unit `testSelectionTakesAnyMessagesInAnyOrder` |
| M5 | Type words in Search messages | Title, text and sender searched; capitals and accents ignored; every word needed | UI `testSearchAndFilterMessages`; Unit `testSearchLooksAtTitleTextAndSender`, `testSearchIgnoresCapitalsAndAccentsAndNeedsEveryWord` |
| M6 | Filter: Unread only, a sender, both | Filters combine with the search; Showing x of y | UI `testSearchAndFilterMessages`; Unit `testFiltersCombine`, `testSenderMenuListsEachOnceAndKeepsTheChosenOne` |
| M7 | Search for something absent | No messages match; Clear filters brings all back | UI `testSearchAndFilterMessages` |
| M8 | With a filter on: Select all, Acknowledge shown, Clear shown | Hidden messages are never touched | UI `testSearchAndFilterMessages`; Unit `testSelectionNeverReachesHiddenMessages`, `testClearingWhileFilteredTouchesOnlyWhatIsShown`, `testClearingUnreadShownMessagesWarns` |
| M9 | Filter on, server without a Trash | Clear shown is off | Unit `testNothingToClearWhenNothingMatchesOrThereIsNoTrash` |
| M10 | Tap a link in a message | Opens straight away | UI `testLinkInAMessageOpensStraightAway`; Unit `testEveryProtocolIsALink`, `testBareWebAndEmailAddresses` |
| M11 | Press and hold a message; untick it | Selecting starts with it; unticking the last ends selecting | UI `testHoldToSelectThenCopySwitchAndShare`; Unit `testHoldingAMessageStartsChoosingWithIt`, `testUntickingTheLastMessageStopsChoosing` |
| M12 | Copy or Share selected messages | Title, text and time, blank line between; "Copied N messages"; share sheet opens | UI `testHoldToSelectThenCopySwitchAndShare`; Unit `testSharedTextIsTitleBodyAndTimeWithABlankLineBetweenMessages`, `testTheTimeInSharedTextNeverSaysToday`, `testCopyingSaysHowManyWereCopied` |
| M13 | Switch to Trash while selecting, and back | The selection is gone | UI `testHoldToSelectThenCopySwitchAndShare` |

## Trash

| ID | Steps | Expected | Checked by |
|----|-------|----------|------------|
| T1 | Restore one, Restore all | Back in Messages | UI `testDeleteUndoRestoreAndDeleteForever` |
| T2 | Delete forever, Empty Trash | Warns it can never come back | UI `testDeleteUndoRestoreAndDeleteForever`; Server `test_delete_forever` |
| T3 | Wait 30 days | Deleted for good; time left shown | Server `test_trash_is_emptied_after_30_days`; Unit `testTimeLeftInTheTrash` |
| T4 | Restore into a full inbox | The rest stay in Trash and the app says so | Unit `testAFullInboxIsReported`; Server `test_restoring_into_a_full_inbox_loses_nothing` |
| T5 | Restore or delete a very long list | Sent in parts | Unit `testAVeryLongListIsSentInParts` |

## Pins, archive, mute and quiet hours

| ID | Steps | Expected | Checked by |
|----|-------|----------|------------|
| P1 | Pin a message; Clear all; delete it on purpose | It stays at the top; Clear all leaves it; deleting asks | UI `testPinnedMessagesStayThroughClearAll`; Unit `OrganiseTests`; Server `PinTest` |
| P2 | Archive several, Undo, archive again | They move and come back | UI `testArchiveThenSearchArchiveAndTrash`; Server `ArchiveTest` |
| P3 | Search in Archive and Trash, then delete shown | Hidden messages are never touched | UI `testArchiveThenSearchArchiveAndTrash` |
| P4 | Mute a sender; set quiet hours | Messages arrive marked silent; errors notify in quiet hours | UI `testMuteASenderAndSetQuietHours`; Server `SilenceTest` |
| P5 | Low Power Mode on | Tunnel dots stop | Unit `OrganiseTests`; the drawing: manual |
| P6 | Many checks over time | History file grows by a line and is rewritten rarely | Unit `OrganiseTests` |
| P7 | Settings > Report a bug / Request a feature | GitHub form with only app and iOS versions | UI `testSettingsOffersFeedback`; Unit `OrganiseTests` |

## Language and time

| ID | Steps | Expected | Checked by |
|----|-------|----------|------------|
| L1 | Run the app in Simplified Chinese | Tabs, buttons and About in Chinese; sender's words unchanged | UI `testTheAppWorksInSimplifiedChinese`; Unit `LanguageTests` |
| L2 | Add English text without Chinese | The test run fails | `scripts/strings.py --audit` |
| L3 | Search Chinese text | Found inside a sentence | Unit `testSearchFindsChineseInsideASentence` |
| L4 | Hooks and server on a Chinese computer; web page in a Chinese browser | Chinese sentences | Server `test_language.py`; the page in a real browser: manual |
| L5 | Read the server log | Local time zone with offset; UTC only when asked | Server `test_logtime.py` |

## Settings and the rest

| ID | Steps | Expected | Checked by |
|----|-------|----------|------------|
| G1 | Display & Accessibility; Reset to defaults | Every choice listed; dark by default | UI `testAboutDisplayAndOfflineChoices`; Unit `testDarkUnlessChosenOtherwise`, `testResetCoversEveryDisplayChoice` |
| G2 | About | Explains security, unlocking, connecting tools, no ads | UI `testAboutDisplayAndOfflineChoices` |
| G3 | Every screen | Same centered title | UI `testEveryTitleIsCentered` |
| G4 | Send test alert | Notification permission asked, alert sent | UI `testSendTestAlert` |
| G5 | Follow address changes | Off until turned on; the app only follows a server that proves itself | UI `testServerHealthAndAddressFinder`; Unit `testAnAddressMustProveItIsTheServer`, `testNeverFromSecureToUnsecured` |

## Manual only

| ID | Steps | Expected |
|----|-------|----------|
| X1 | Restart the Mac and sign in | The server starts by itself; `npm run service:status` shows it; the tunnel address is new |
| X2 | On a physical iPhone: connect, receive, scroll, search | Works the same as in the simulator |
| X3 | Long-press the test alert and tap Acknowledge | The message is marked read |
| X4 | Web app on the iPhone Home Screen: send with `notify.sh` | The push arrives |
| X5 | Turn on Reduce motion with traffic flowing | The tunnel dots stay still |
| X6 | Largest text size on Messages with a filter on | Buttons stack; nothing is cut off |
| X7 | A Chinese speaker reads every screen | The wording is natural |
