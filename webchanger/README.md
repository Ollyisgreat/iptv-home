# TV Home picture changer (for your own website)

A small password-protected page: upload a picture or paste a link, add a title, press **Save to TV**.
The Fire TV's Glass theme switches within about 20 seconds. Past pictures stay in a list you can tap to show again.

## Install (needs PHP 8+, which most web hosting has)
1. Open `config.php` and change `change-me` to your own password.
2. Upload this whole folder to your hosting, e.g. as `public_html/tv/` (File Manager or FTP).
   Keep the `data` folder; it must be writable (permissions 755 usually works).
3. Visit `https://your-domain/tv/`, sign in, and set a picture.
4. On the TV: TV Home → Settings → Theme **Glass**, and in **Glass theme picture** put
   `https://your-domain/tv/glass.php`, then press Back.
