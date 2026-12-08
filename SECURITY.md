# Security

Meerkat watches your processes and can stop them, so it keeps to a few firm rules.

## What Meerkat promises

- **It only sees your own processes.** It reads the process table through macOS's libproc, limited to processes running as you. It doesn't run other programs to find them and needs no administrator rights.
- **It stops a process only when you ask.** Stop sends the server and its workers the normal request to quit (`SIGTERM`). Force Stop (`SIGKILL`) is offered only after that hasn't worked. Each process is matched by its ID and its start time, so a process that reused a stopped one's number is never touched.
- **It never takes focus by itself.** The panel opens without making Meerkat the active app. Only something you clicked (an update's details, a check you started) brings a window forward.
- **Reading never touches the network.** The only thing Meerkat sends online is a request to GitHub for the newest release, and only if you've turned update checks on.
- **Updates can't be faked.** An update replaces Meerkat only if it's signed with Meerkat's Developer ID (team SWL693359D), notarized by Apple, and newer than the copy you have. The zip is checked for links and unsafe paths before it's unpacked.

## Reporting a problem

Please report security problems privately through GitHub's **Report a vulnerability** button on this repository's Security tab rather than in a public issue. Include your macOS version and a way to make the problem happen.
