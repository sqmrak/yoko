# downloads

open Downloads from the page menu. the badge counts active transfers.
tap a transfer for its available actions. tap a finished file to preview
it or open it in another app. swipe a saved file to delete it.

## choosing a name

`YKDownloadDelegate` replaces the shell file picker. the suggested name,
content disposition, URL and MIME type go through the network filename
helper. the delegate takes the last path component. it rejects empty,
hidden and parent names, the partial-file extension and transfers marked
dangerous or insecure.

the reservation tracker chooses an unused path. the returned parent must
still be the downloads directory. a transfer writes a `.crdownload` file
until completion. a second download with the same name gets its own path.

## finding a file

the base is the app's Documents directory. when the home directory ends in
`mobile`, files go under `Yoko/Downloads` there. in an app container they go
under `Downloads`. the list reads regular files in modification order,
newest first. hidden entries and unfinished files stay out of the list.

directory scans run off the main thread. only the latest scan can replace
the rows. active transfers come from the download manager and lose their
observer when they finish or the delegate shuts down.

## interruptions

pause and resume act on the current transfer. ios can suspend the process
in the background. a fresh launch can list completed files but cannot pick
up a transfer from its partial file. check both a cancelled transfer and
two downloads with the same suggested name when changing this code.
