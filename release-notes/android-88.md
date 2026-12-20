## Yorin 0.22.28 (88)

The CloudStream add-on installs again, and removing CloudStream repositories works without it.

### Fixed

- **CloudStream add-on install:** the add-on installs again. It was published with the wrong signature; the fixed add-on is out now. When an install fails, Yorin says why: a wrong signature, installs from Yorin blocked by Android (with an **Open settings** button), cancelled, or an old add-on in the way (with a **Remove old add-on** button). Only real network problems ask you to check your connection.
- **Remove repository:** removing a CloudStream repository works right away, even without the add-on, and so does removing a single extension.
