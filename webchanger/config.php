<?php
// ---- change this before uploading ----
const CHANGER_PASSWORD = 'change-me';
// --------------------------------------
const DATA_FILE  = __DIR__ . '/data/glass.json';
const IMAGE_DIR  = __DIR__ . '/data/images';
const KEEP_IMAGES = 40;          // older uploads are tidied away
const MAX_UPLOAD_MB = 15;

function base_url(): string {
    $https = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') || (($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https');
    $dir = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'])), '/');
    return ($https ? 'https' : 'http') . '://' . $_SERVER['HTTP_HOST'] . $dir . '/';
}
function load_state(): array {
    $s = is_file(DATA_FILE) ? json_decode((string)file_get_contents(DATA_FILE), true) : null;
    return is_array($s) ? $s + ['current' => null, 'history' => []] : ['current' => null, 'history' => []];
}
function save_state(array $s): void {
    if (!is_dir(dirname(DATA_FILE))) mkdir(dirname(DATA_FILE), 0755, true);
    $tmp = DATA_FILE . '.tmp';
    file_put_contents($tmp, json_encode($s, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE));
    rename($tmp, DATA_FILE);
}
