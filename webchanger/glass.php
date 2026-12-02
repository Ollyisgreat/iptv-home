<?php
// What the TV reads. Put this page's address in TV Home → Settings → "Glass theme picture".
require __DIR__ . '/config.php';
header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Cache-Control: no-store, max-age=0');
$s = load_state();
$c = $s['current'] ?? null;
if (!$c) { echo '{"title":"","subtitle":"","image":""}'; exit; }
$img = $c['image'] ?? '';
if ($img !== '' && !preg_match('~^https?://~i', $img)) $img = base_url() . 'data/images/' . rawurlencode($img);
echo json_encode(['title' => $c['title'] ?? '', 'subtitle' => $c['subtitle'] ?? '', 'image' => $img, 'changed' => $c['at'] ?? 0],
    JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
