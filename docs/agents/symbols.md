# Symbols

One symbol means one thing in the whole app, and one thing always has the
same symbol, on the phone and the desktop (obf-1423). This table is the
list: every symbol the two apps draw stands in it once, with what it
means. `test/symbols_test.dart` fails when an app uses a symbol that is
not here, when one stands here twice, and when two have the same meaning.

Names are those of Flutter's `Icons`; the desktop's `icons.rs` holds the
same symbols by their codepoints. The symbols a person picks for an Area
or a Topic are theirs and stand in `area_look.dart`, not here. Frogs have
a drawing of their own.

Before a new symbol: look whether its meaning is here already. If not,
draw it large without its words and ask two cold readers, told only the
page it stands on, what it does. Both must name it; then add its row.

## Doing something

| Symbol                            | Meaning                                             |
|-----------------------------------|-----------------------------------------------------|
| `add`                             | Add, or make a new one                              |
| `remove`                          | One less                                            |
| `close`                           | Close, clear, decline, or take one entry off a list |
| `check`                           | Yes: accept, done, this one is chosen               |
| `delete_outline`                  | Delete, or move to the Trash                        |
| `delete_forever_outlined`         | Delete for good                                     |
| `restore_from_trash`              | The Trash, and taking something back out of it      |
| `edit_outlined`                   | Edit, change or rename                              |
| `edit_off_outlined`               | Only read, change nothing                           |
| `undo`                            | Undo                                                |
| `redo`                            | Redo                                                |
| `reply_all_outlined`              | Put a Note back as it was before the changes        |
| `save_outlined`                   | Save, also as a file                                |
| `content_cut`                     | Cut out                                             |
| `content_copy_outlined`           | Copy                                                |
| `content_paste_go_outlined`       | Paste                                               |
| `search`                          | Search                                              |
| `manage_search`                   | Search all Notes                                    |
| `swap_horizontal_circle_outlined` | Find and replace                                    |
| `keyboard_double_arrow_down`      | The next place found                                |
| `keyboard_double_arrow_up`        | The place found before                              |
| `refresh`                         | Read it again                                       |
| `restart_alt`                     | Start over                                          |
| `screen_rotation`                 | Turn the page sideways, or upright                  |
| `difference_outlined`             | Two versions side by side                           |
| `open_in_full`                    | Open it large                                       |
| `open_in_new`                     | Open it outside: another app, another window        |
| `power_settings_new`              | Turn off                                            |
| `play_arrow`                      | Listen                                              |
| `stop`                            | Stop                                                |
| `pause_circle_outline`            | Pause a Routine, or paused                          |
| `play_circle_outline`             | End the pause                                       |
| `print_outlined`                  | Print                                               |

## Getting around

| Symbol                             | Meaning                                        |
|------------------------------------|------------------------------------------------|
| `more_vert`                        | More for this thing                            |
| `more_horiz`                       | More than fits here                            |
| `expand_more`                      | Show what is folded                            |
| `expand_less`                      | Fold it away                                   |
| `add_box_outlined`                 | Open a branch of a tree: the + of a folded row |
| `indeterminate_check_box_outlined` | Fold that branch: the − of an open row         |
| `receipt_long_outlined`            | The whole Note at once                         |
| `auto_stories_outlined`            | The Note in pages                              |
| `chevron_right`                    | The next one, or go in                         |
| `chevron_left`                     | The one before                                 |
| `arrow_back`                       | Back                                           |
| `arrow_forward`                    | Forward, or what comes after                   |
| `arrow_drop_down`                  | Pick another value                             |
| `toc`                              | The headings of a Note                         |
| `widgets_outlined`                 | Dashboard                                      |
| `settings_outlined`                | Settings                                       |
| `info_outline`                     | About, or a hint                               |
| `help_outline`                     | Help                                           |
| `menu_book_outlined`               | The documentation                              |

## Moving, sorting, tables

| Symbol                          | Meaning                            |
|---------------------------------|------------------------------------|
| `arrow_upward`                  | Move up                            |
| `arrow_downward`                | Move down                          |
| `first_page`                    | Move to the start                  |
| `last_page`                     | Move to the end                    |
| `west`                          | Move left                          |
| `east`                          | Move right                         |
| `open_with`                     | The ways to move a row or a column |
| `drag_handle`                   | Drag to move                       |
| `sort`                          | Choose the order                   |
| `trending_up`                   | In order, the smallest first       |
| `trending_down`                 | In order, the largest first        |
| `format_list_numbered`          | One after another, as numbered     |
| `swap_vert`                     | Change the order of a list         |
| `skip_next_outlined`            | Another one instead                |
| `swap_vertical_circle_outlined` | The other way round                |
| `sync_alt`                      | From one account to another        |
| `table_chart_outlined`          | A table                            |
| `grid_on`                       | Show the text as a table           |

## Notes and their kinds

| Symbol                            | Meaning                               |
|-----------------------------------|---------------------------------------|
| `notes`                           | A Note                                |
| `library_books_outlined`          | All Notes, or a person's Notes        |
| `edit_note`                       | Write something down                  |
| `checklist`                       | Checklist                             |
| `shopping_cart_outlined`          | Shopping List                         |
| `add_shopping_cart`               | Put into a Shopping List              |
| `bar_chart`                       | Tally                                 |
| `fitness_center`                  | Session                               |
| `account_circle_outlined`         | Login                                 |
| `person_outline`                  | A person                              |
| `people_outline`                  | People                                |
| `account_balance_wallet_outlined` | Account                               |
| `category_outlined`               | The kind of a Note                    |
| `note_add_outlined`               | Make a Note of it                     |
| `join_full_outlined`              | Merge: make one of two                |
| `call_split`                      | Split: make a part a Note of its own  |
| `sync_problem_outlined`           | Conflicts                             |
| `drive_file_move_outline`         | File or move it into another place    |
| `folder`                          | An Area without a symbol of its own   |
| `folder_outlined`                 | Areas and Topics                      |
| `folder_open_outlined`            | Choose a folder or a file             |
| `inbox_outlined`                  | Unsorted                              |
| `assignment_returned_outlined`    | Take someone else's Notes over        |
| `tag`                             | Tags                                  |
| `star`                            | A Favourite                           |
| `star_border`                     | Not a Favourite                       |
| `flag_outlined`                   | Importance, the setting               |
| `priority_high`                   | Important, and the mark of a tap      |
| `low_priority`                    | Unimportant                           |
| `horizontal_rule`                 | Nothing special: normal, nothing due  |
| `filter_alt_outlined`             | Leave unimportant Notes out           |
| `filter_alt_off_outlined`         | Show unimportant Notes too            |
| `hub_outlined`                    | Relate to another Note                |
| `account_tree_outlined`           | Part of another Note                  |
| `topic_outlined`                  | About another Note                    |
| `link`                            | A link                                |
| `add_link`                        | A link to a page of the app           |
| `link_off`                        | Take it out of there                  |
| `tune`                            | What is set for this Note or Relation |
| `cleaning_services_outlined`      | Tidy and Grooming                     |
| `highlight_alt_outlined`          | Select several                        |
| `select_all`                      | Select all                            |
| `deselect`                        | Select none                           |
| `view_headline`                   | Short cards                           |
| `view_agenda_outlined`            | Full cards                            |
| `history`                         | What was before                       |
| `schedule`                        | When it was written, or still to come |
| `manage_history`                  | What is noted with every new Note     |
| `redeem_outlined`                 | Pack                                  |
| `playlist_add`                    | Add to what is there already          |
| `playlist_remove`                 | A line is gone                        |
| `auto_delete_outlined`            | Goes to the Trash by itself           |

## Days and alarms

| Symbol                           | Meaning                                                |
|----------------------------------|--------------------------------------------------------|
| `today_outlined`                 | The Agenda                                             |
| `calendar_month_outlined`        | Month calendar                                         |
| `event_outlined`                 | A date                                                 |
| `sports_score_outlined`          | The last day                                           |
| `event_note_outlined`            | The phone's calendar and its appointments              |
| `event_available_outlined`       | Put it into the phone's calendar                       |
| `upload_outlined`                | Write Routines and Reminders into the phone's calendar |
| `edit_calendar_outlined`         | The schedule                                           |
| `numbers`                        | How a date is written                                  |
| `view_week_outlined`             | The first day of the week                              |
| `date_range_outlined`            | A count for each weekday                               |
| `add_alarm`                      | Get reminded of it                                     |
| `alarm`                          | Agenda and alarms                                      |
| `alarm_on`                       | Set the alarms up                                      |
| `alarm_off`                      | Alarms do not ring                                     |
| `notifications_outlined`         | Reminder                                               |
| `notifications_off_outlined`     | Quiet today                                            |
| `notifications_active_outlined`  | End the quiet day                                      |
| `notifications_paused_outlined`  | The time until it rings again                          |
| `repeat`                         | Routine                                                |
| `replay`                         | Ring again when nobody answers                         |
| `snooze`                         | Later                                                  |
| `pending_actions_outlined`       | All Routines and Reminders                             |
| `nights_stay_outlined`           | Quiet Hours                                            |
| `wb_twilight`                    | When the day begins                                    |
| `music_note_outlined`            | The alarm's sound                                      |
| `audio_file_outlined`            | A sound of your own                                    |
| `check_circle`                   | Done                                                   |
| `check_circle_outline`           | Has been done                                          |
| `cancel`                         | Missed                                                 |
| `remove_circle_outline`          | Skipped                                                |
| `timelapse`                      | Done in part                                           |
| `radio_button_unchecked`         | Not done yet, or not the one chosen                    |
| `radio_button_checked`           | The one chosen                                         |
| `done_all`                       | All seen                                               |
| `local_fire_department_outlined` | Streak                                                 |

## Tallies and Sessions

| Symbol                    | Meaning                                |
|---------------------------|----------------------------------------|
| `filter_3_outlined`       | Sets                                   |
| `track_changes`           | Target                                 |
| `straighten`              | Unit                                   |
| `functions`               | How several entries become one number  |
| `add_circle_outline`      | Their sum                              |
| `vertical_align_top`      | Their largest                          |
| `stacked_bar_chart`       | What one bar stands for                |
| `check_box_outlined`      | Tick box, ticked                       |
| `check_box_outline_blank` | Tick box, empty                        |
| `autorenew`               | Comes back after a while               |
| `onetwothree`             | How many                               |
| `alt_route`               | How a Session picks                    |
| `shuffle`                 | At random                              |
| `equalizer_outlined`      | The ones with the fewest entries first |
| `toggle_on`               | Switched on                            |
| `toggle_off`              | Switched off                           |
| `history_toggle_off`      | Show when it was ticked                |

## Money

| Symbol                     | Meaning                |
|----------------------------|------------------------|
| `payments_outlined`        | Finances               |
| `euro_outlined`            | Currency               |
| `account_balance_outlined` | A bank                 |
| `credit_card`              | A payment card         |
| `pie_chart_outline`        | Categories of spending |
| `storefront_outlined`      | Payee rules            |

## Files, photos, voice

| Symbol                       | Meaning                         |
|------------------------------|---------------------------------|
| `attach_file`                | A file                          |
| `image_outlined`             | A picture                       |
| `photo_camera_outlined`      | Take a photo                    |
| `photo_library_outlined`     | Gallery                         |
| `broken_image_outlined`      | The picture is not here         |
| `mic_none`                   | Voice                           |
| `mic_off_outlined`           | When a recording ends by itself |
| `graphic_eq`                 | Playing                         |
| `speed`                      | How fast a recording plays      |
| `settings_voice_outlined`    | The speech model                |
| `document_scanner_outlined`  | Read the text out of it         |
| `hourglass_top_outlined`     | Being worked on, running now    |
| `picture_as_pdf_outlined`    | A PDF                           |
| `description_outlined`       | A text document                 |
| `grid_on_outlined`           | A spreadsheet                   |
| `article_outlined`           | A plain text file               |
| `insert_drive_file_outlined` | Any other file                  |

## Sending, bringing in, other devices

| Symbol                         | Meaning                                |
|--------------------------------|----------------------------------------|
| `share_outlined`               | Share                                  |
| `send_outlined`                | Send to a person                       |
| `send_to_mobile_outlined`      | To or from an app nearby               |
| `file_upload_outlined`         | Export                                 |
| `file_download_outlined`       | Import                                 |
| `cloud_download_outlined`      | Load from the internet                 |
| `drive_folder_upload_outlined` | Import a folder                        |
| `sticky_note_2_outlined`       | From Google Keep, or a Note's own text |
| `contacts_outlined`            | The phone's contacts                   |
| `contact_page_outlined`        | A vCard file                           |
| `install_mobile_outlined`      | Write to this phone                    |
| `mail_outline`                 | Mail                                   |
| `mark_email_unread_outlined`   | Something sent to you waits            |
| `reply`                        | Send yours back                        |
| `qr_code_2`                    | Show a code                            |
| `qr_code_scanner`              | Scan a code                            |
| `devices_outlined`             | Devices of your own                    |
| `computer_outlined`            | The computer                           |
| `folder_shared_outlined`       | A shared folder                        |
| `sync`                         | Synchronise                            |
| `sync_disabled`                | Does not synchronise                   |
| `backup_outlined`              | Backup                                 |
| `restore_page_outlined`        | Bring a Backup back                    |
| `signal_cellular_alt`          | Mobile data                            |
| `update`                       | Needs a newer version                  |

## People and trust

| Symbol                      | Meaning                                |
|-----------------------------|----------------------------------------|
| `person_add_alt_1_outlined` | Add a person                           |
| `person_remove_outlined`    | Take a person off                      |
| `person_search_outlined`    | Pick a person                          |
| `block`                     | Block a person                         |
| `verified_user`             | Verified, or verify by comparing codes |
| `gpp_maybe_outlined`        | Not verified                           |

## Locked and hidden

| Symbol                    | Meaning                       |
|---------------------------|-------------------------------|
| `lock_outline`            | Locked                        |
| `lock_open_outlined`      | Open, not locked or blocked   |
| `fingerprint`             | Fingerprint                   |
| `pin_outlined`            | PIN                           |
| `lock_clock_outlined`     | Lock after a while            |
| `folder_off_outlined`     | Areas that stay locked        |
| `visibility_outlined`     | Show what is covered          |
| `visibility_off_outlined` | Cover it                      |
| `shield_outlined`         | Hidden from AI                |
| `casino_outlined`         | Make a password               |
| `password_outlined`       | The phone's passwords         |
| `key_outlined`            | Passkeys and stored passwords |
| `public`                  | A website                     |
| `android`                 | An Android app                |

## Ask

| Symbol                     | Meaning          |
|----------------------------|------------------|
| `question_answer_outlined` | Ask              |
| `psychology`               | The AI model     |
| `add_comment_outlined`     | A new chat       |
| `forum_outlined`           | Earlier chats    |
| `report_outlined`          | Report an answer |

## Text

| Symbol                   | Meaning                                |
|--------------------------|----------------------------------------|
| `text_format`            | Text format                            |
| `text_fields`            | Formatted text                         |
| `short_text`             | Plain text, also a table shown as text |
| `code`                   | Code                                   |
| `data_object`            | A block of code                        |
| `format_bold`            | Bold                                   |
| `format_italic`          | Italic                                 |
| `format_underlined`      | Underline                              |
| `format_strikethrough`   | Strike through                         |
| `format_size`            | Text size                              |
| `format_color_text`      | Text colour                            |
| `border_color`           | Highlight                              |
| `format_color_reset`     | No colour                              |
| `format_list_bulleted`   | A list with dots                       |
| `format_quote`           | A quote                                |
| `format_indent_increase` | Put under the line above               |
| `format_indent_decrease` | Move a line out                        |
| `format_align_left`      | Align left                             |
| `format_align_center`    | Centre                                 |
| `format_align_right`     | Align right                            |
| `arrow_right_alt`        | Draw an arrow                          |
| `circle_outlined`        | Draw a ring                            |
| `circle`                 | A colour                               |
| `arrow_left`             | The cursor to the left                 |
| `arrow_right`            | The cursor to the right                |

## How the app looks

| Symbol                         | Meaning                                   |
|--------------------------------|-------------------------------------------|
| `palette_outlined`             | Look                                      |
| `settings_brightness_outlined` | As the phone has it                       |
| `light_mode_outlined`          | Light                                     |
| `dark_mode_outlined`           | Dark                                      |
| `touch_app_outlined`           | Fat fingers                               |
| `interests_outlined`           | Pictograms: large symbols on every button |
| `keyboard_outlined`            | Type in two rows                          |
| `hide_source`                  | No symbol                                 |
| `extension_outlined`           | Other settings                            |
| `lightbulb_outline`            | Show tips                                 |
| `tips_and_updates_outlined`    | Show the tips again                       |
| `add_to_home_screen`           | Put it on the home screen                 |

## The place and the app it came from

| Symbol                      | Meaning              |
|-----------------------------|----------------------|
| `place_outlined`            | A place              |
| `add_location_alt_outlined` | Name this place      |
| `bluetooth`                 | A Bluetooth device   |
| `apps`                      | The app it came from |

## About the app

| Symbol                  | Meaning          |
|-------------------------|------------------|
| `auto_awesome_outlined` | New here         |
| `feedback_outlined`     | Send feedback    |
| `bug_report_outlined`   | Report a problem |
| `privacy_tip_outlined`  | Privacy policy   |
| `gavel`                 | Licences         |
| `coffee_outlined`       | Buy me a coffee  |
| `healing_outlined`      | The app stopped  |
| `warning_amber`         | Careful          |
