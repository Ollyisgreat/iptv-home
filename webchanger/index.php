<?php
// TV Home picture changer: upload a picture or paste a link, the TV switches within ~20 seconds.
require __DIR__ . '/config.php';
session_start();

if (isset($_POST['password'])) {
    if (hash_equals(CHANGER_PASSWORD, (string)$_POST['password'])) { session_regenerate_id(true); $_SESSION['ok'] = true; }
    else $err = 'Wrong password';
}
if (isset($_GET['logout'])) { session_destroy(); header('Location: ./'); exit; }
$ok = !empty($_SESSION['ok']) && CHANGER_PASSWORD !== 'change-me';
if (!empty($_SESSION['ok']) && CHANGER_PASSWORD === 'change-me') $err = 'Set your password in config.php first.';
if (empty($_SESSION['csrf'])) $_SESSION['csrf'] = bin2hex(random_bytes(16));
$h = fn($v) => htmlspecialchars((string)$v, ENT_QUOTES, 'UTF-8');
$msg = '';

if ($ok && $_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['act'])) {
    if (!hash_equals($_SESSION['csrf'], (string)($_POST['csrf'] ?? ''))) { http_response_code(400); exit('Please reload the page and try again.'); }
    $s = load_state();
    $title = trim((string)($_POST['title'] ?? ''));
    $sub   = trim((string)($_POST['subtitle'] ?? ''));
    $image = null;

    if ($_POST['act'] === 'save') {
        if (!empty($_FILES['file']['tmp_name']) && is_uploaded_file($_FILES['file']['tmp_name'])) {
            $f = $_FILES['file'];
            $info = @getimagesize($f['tmp_name']);
            $ext = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp'][$info['mime'] ?? ''] ?? null;
            if ($f['size'] > MAX_UPLOAD_MB * 1048576) $msg = 'That picture is over ' . MAX_UPLOAD_MB . ' MB.';
            elseif (!$ext) $msg = 'Please upload a JPG, PNG or WebP picture.';
            else {
                if (!is_dir(IMAGE_DIR)) mkdir(IMAGE_DIR, 0755, true);
                $name = date('Ymd-His') . '-' . bin2hex(random_bytes(3)) . '.' . $ext;   // new name every time, so the TV always sees a change
                if (move_uploaded_file($f['tmp_name'], IMAGE_DIR . '/' . $name)) $image = $name; else $msg = 'Upload failed (check the data folder is writable).';
            }
        } elseif (trim((string)($_POST['url'] ?? '')) !== '') {
            $u = trim((string)$_POST['url']);
            if (preg_match('~^https?://~i', $u)) $image = $u; else $msg = 'Links need to start with https://';
        } elseif (!empty($s['current']['image'])) {
            $image = $s['current']['image'];      // just changing the words
        } else $msg = 'Choose a picture or paste a link.';
    } elseif ($_POST['act'] === 'pick') {
        $i = (int)($_POST['i'] ?? -1);
        $p = $s['history'][$i] ?? null;
        if ($p) { $image = $p['image']; $title = $p['title']; $sub = $p['subtitle']; }
    } elseif ($_POST['act'] === 'forget') {
        $i = (int)($_POST['i'] ?? -1);
        if (isset($s['history'][$i])) { array_splice($s['history'], $i, 1); save_state($s); $msg = 'Removed from history.'; }
    }

    if ($image !== null) {
        $cur = ['image' => $image, 'title' => $title, 'subtitle' => $sub, 'at' => time()];
        $s['current'] = $cur;
        $s['history'] = array_values(array_filter($s['history'], fn($x) => !($x['image'] === $image && $x['title'] === $title && $x['subtitle'] === $sub)));
        array_unshift($s['history'], $cur);
        $s['history'] = array_slice($s['history'], 0, KEEP_IMAGES);
        // tidy away uploads no longer in the history
        $keep = array_map(fn($x) => $x['image'], $s['history']);
        foreach (glob(IMAGE_DIR . '/*') ?: [] as $file) if (!in_array(basename($file), $keep, true)) @unlink($file);
        save_state($s);
        $msg = 'Saved, the TV will switch within about 20 seconds.';
    }
    $_SESSION['msg'] = $msg;
    header('Location: ./'); exit;
}
if (!empty($_SESSION['msg'])) { $msg = $_SESSION['msg']; unset($_SESSION['msg']); }
$s = $ok ? load_state() : ['current' => null, 'history' => []];
$src = fn($img) => preg_match('~^https?://~i', (string)$img) ? $img : 'data/images/' . rawurlencode((string)$img);
?><!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>TV Home picture</title>
<style>
:root{--bg:#0b0c10;--panel:#16181f;--line:#2a2d36;--text:#f3f3f5;--muted:#9a9aa3;--accent:#0a84ff}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);font:16px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif}
main{max-width:860px;margin:0 auto;padding:24px 16px 60px}h1{font-size:26px;margin:0 0 4px}p.m{color:var(--muted);margin:0 0 20px}
.now{position:relative;border-radius:18px;overflow:hidden;aspect-ratio:16/9;background:#000 center/cover;margin-bottom:22px;border:1px solid var(--line)}
.now .t{position:absolute;left:5%;top:12%;font-weight:800;font-size:clamp(22px,6vw,52px);letter-spacing:.3em;text-transform:uppercase;text-shadow:0 3px 18px rgba(0,0,0,.5)}
.now .s{position:absolute;left:5%;top:calc(12% + clamp(34px,8vw,72px));font-weight:600;text-shadow:0 2px 10px rgba(0,0,0,.6)}
form.card{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:18px;display:grid;gap:12px}
label{font-size:14px;color:var(--muted)}input[type=text],input[type=url],input[type=password]{width:100%;padding:12px 14px;border-radius:10px;border:1px solid var(--line);background:#0f1116;color:var(--text);font-size:16px}
input[type=file]{color:var(--muted)}button{padding:12px 18px;border-radius:999px;border:0;background:var(--accent);color:#fff;font-weight:700;font-size:16px;cursor:pointer}
.or{text-align:center;color:var(--muted);font-size:13px}.msg{background:#13351f;border:1px solid #1f6b3a;padding:10px 14px;border-radius:10px;margin-bottom:16px}.err{background:#3a1416;border-color:#7a2a2e}
h2{font-size:18px;margin:28px 0 12px}.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(180px,1fr));gap:12px}
.h{background:var(--panel);border:1px solid var(--line);border-radius:12px;overflow:hidden}.h .i{aspect-ratio:16/9;background:#000 center/cover}
.h .b{padding:8px 10px;display:flex;gap:6px;align-items:center;justify-content:space-between}.h .n{font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.h button{padding:6px 12px;font-size:13px}.h .x{background:transparent;color:var(--muted);padding:6px}.top{display:flex;justify-content:space-between;align-items:baseline}
.top a{color:var(--muted);font-size:14px}code{background:#0f1116;padding:2px 6px;border-radius:6px}
</style></head><body><main>
<?php if (!$ok): ?>
  <h1>TV Home picture</h1><p class="m">Sign in to change the Glass theme picture.</p>
  <?php if (!empty($err)): ?><div class="msg err"><?= $h($err) ?></div><?php endif ?>
  <form class="card" method="post"><label>Password</label><input type="password" name="password" autofocus><button>Sign in</button></form>
<?php else: $c = $s['current']; ?>
  <div class="top"><h1>TV Home picture</h1><a href="?logout=1">Sign out</a></div>
  <p class="m">Changes show on the TV within about 20 seconds.</p>
  <?php if ($msg): ?><div class="msg<?= str_starts_with($msg, 'Saved') || str_starts_with($msg, 'Removed') ? '' : ' err' ?>"><?= $h($msg) ?></div><?php endif ?>
  <div class="now" style="<?= $c ? 'background-image:url(&quot;' . $h($src($c['image'])) . '&quot;)' : '' ?>">
    <div class="t"><?= $h($c['title'] ?? '') ?></div><div class="s"><?= $h($c['subtitle'] ?? '') ?></div>
  </div>
  <form class="card" method="post" enctype="multipart/form-data">
    <input type="hidden" name="csrf" value="<?= $h($_SESSION['csrf']) ?>"><input type="hidden" name="act" value="save">
    <label>Upload a picture (JPG / PNG / WebP, wide works best)</label><input type="file" name="file" accept="image/*">
    <div class="or">or</div>
    <label>Paste a picture link</label><input type="url" name="url" placeholder="https://…/picture.jpg">
    <label>Title (big spaced letters, optional)</label><input type="text" name="title" value="<?= $h($c['title'] ?? '') ?>">
    <label>Smaller line under it (optional)</label><input type="text" name="subtitle" value="<?= $h($c['subtitle'] ?? '') ?>">
    <button>Save to TV</button>
    <div class="or">Leave the picture empty to just change the words.</div>
  </form>
  <?php if ($s['history']): ?><h2>Recent pictures, tap to show again</h2><div class="grid">
    <?php foreach ($s['history'] as $i => $p): ?>
      <div class="h"><div class="i" style="background-image:url(&quot;<?= $h($src($p['image'])) ?>&quot;)"></div>
        <div class="b"><span class="n"><?= $h($p['title'] ?: '(no title)') ?></span>
          <form method="post"><input type="hidden" name="csrf" value="<?= $h($_SESSION['csrf']) ?>"><input type="hidden" name="i" value="<?= $i ?>">
            <button name="act" value="pick">Show</button><button class="x" name="act" value="forget" title="Remove">✕</button></form></div></div>
    <?php endforeach ?></div><?php endif ?>
  <h2>On the TV</h2><p class="m">TV Home → Settings → Theme: <b>Glass</b>, and in <b>Glass theme picture</b> put:<br><code><?= $h(base_url() . 'glass.php') ?></code></p>
<?php endif ?>
</main></body></html>
