# OPlus LE Audio Unlock

ColorOS の LE Audio ホワイトリストを回避し、OPPO / OnePlus 以外の LE Audio 対応イヤホンを LC3 で接続できるようにする Magisk / KernelSU モジュールです。

動作確認: OPPO Find N6（CPH2765）`CPH2765_16.0.10.500(EX01)` と MOONDROP Sparxie の組み合わせ

## 何が問題だったか

ColorOS の Bluetooth スタック（`libbluetooth_jni.so`）は、OPPO 独自のベンダー ID や LEA ビットを持たない機器を、次の2か所で LE Audio 非対応として扱います。

1. **広告データの書き換え**: LE 広告から LE Audio の UUID（ASCS / PACS など）を削除します。ログには `adv data modified: removal of lea uuids` と出ます。
2. **GATT 探索結果の絞り込み**: サービス探索で PACS / ASCS / CSIS / VCS を見つけても、Battery（0x180F）以外は捨てます。

その結果、LE Audio プロファイルが「禁止」に設定され、Classic（AAC など）でしか接続されません。

`persist.sys.oplus.bt.le_audio_white_list_enable=false` を設定しても、この2つの処理は止まりません。

## モジュールがすること

インストール時に、端末の `/system/lib64/libbluetooth_jni.so` をコピーして2命令だけ書き換え、systemless で差し替えます。

| オフセット | 元の命令 | 変更後 | 効果 |
| --- | --- | --- | --- |
| `0x4e22d4` | `cbnz w2, 0x4e356c` | `b 0x4e356c` | 広告データから LE Audio UUID を削除しない |
| `0x59c25c` | `bl 0x484074` | `mov w0, #1` | GATT 探索結果の LE Audio UUID を残す |

オフセットはビルドごとに違うため、純正ライブラリの sha256 が一致しない場合はインストールを中止します。

- 純正: `3700bc9bb8aca6adca6b67ac2e5562bde6a3635f7a4f562ab0570934798ba658`
- パッチ後: `51f4b02ddb21d2e6b93c9eb112c7a3fdb3029bb89d890ff76548e70704c701b6`

### 起動時の処理（service.sh）

一時 root などでモジュールのマウントが zygote の起動より遅れると、`/system/lib64` の差し替えが Bluetooth プロセスに届きません。root ツールが起動後にフレームワークを再起動する場合もあります。

そこで `service.sh` が起動後最大10分間、次の処理を繰り返します。

1. zygote のマウント名前空間にパッチ版ライブラリを直接バインドマウントする
2. `com.android.bluetooth` が純正ライブラリで動いていれば再起動する
3. パッチ版で30秒安定したら、`connect-all` で LE Audio イヤホンを接続し、イヤホン側の音量を設定する

結果は `/data/adb/modules/oplus-leaudio-unlock/service.log` に記録されます。

## 使い方

1. モジュールをインストールして再起動します。
2. イヤホンの登録をすべて解除してから、ペアリングし直します。
3. 接続されないときは、アクションボタン（`action.sh`）を押すか、次のコマンドを実行します。

```sh
sh /data/adb/modules/oplus-leaudio-unlock/leatool.sh list
sh /data/adb/modules/oplus-leaudio-unlock/leatool.sh connect-all 128
```

### イヤホン側の音量（hw_volume）

接続時に、イヤホン自体の音量を `hw_volume` の値（0〜255、既定は `128`）に設定し、その後 VCP（音量制御プロファイル）を無効にします。以後の音量調整はスマホ側のソフトウェア音量だけで行われます。

- スマホの音量1でも大きすぎるときは値を下げ、最大で物足りないときは上げてください。
- 値を変えるには `/data/adb/modules/oplus-leaudio-unlock/hw_volume` を書き換えて、アクションボタンを押します。モジュールを更新しても設定は引き継がれます。
- `off` と書くとイヤホン側の音量には触れません（VCP の設定も変えません）。

### leatool のコマンド

root（または system 権限 uid 1000）で `app_process` から動く補助ツールです。ソースは `tools/src/LeaTool.java` にあります。

| コマンド | 内容 |
| --- | --- |
| `list` | 登録済み機器の LE Audio UUID、各プロファイルのポリシーと接続状態を表示 |
| `connect <MAC> [hwVolume]` | LE Audio / CSIP を許可し、BASS を禁止してから LE Audio で接続。`hwVolume` を指定するとイヤホン側の音量も設定 |
| `connect-all [hwVolume]` | LE Audio が許可されている登録済み機器をすべて接続 |
| `hw-volume <0-255> <MAC>...` | VCP を一時的に接続してイヤホン側の音量を設定し、VCP を無効に戻す |
| `vcp-volume <MAC> <0-255>` | VCP の `setDeviceVolume` をそのまま呼ぶ（VCP 接続中のみ） |
| `classic-off <MAC>` | A2DP / HFP を禁止（LE で接続させたいときに使う） |
| `classic-on <MAC>` | A2DP / HFP を許可に戻す |
| `policy <MAC> <profileId> <value>` | `setConnectionPolicy` をそのまま呼ぶ |

## 既知の問題と対処

- **自動で再接続しない**: ColorOS は Targeted Announcement を受けたときだけ LE Audio を自動接続しますが、Sparxie は General Announcement しか出しません。起動直後は `service.sh` が接続しますが、Bluetooth を入れ直した後やケースから出し直した後は、`connect-all` かアクションボタンで接続してください。
- **Classic で接続されてしまう**: 左右のどちらかが Classic で接続中だと、イヤホンが LE 接続を受け付けないことがあります。その場合は `classic-off <MAC>` を実行します。Sparxie は Classic と LE で別アドレスを使い、片方のアドレスは Classic と共用です。
- **BASS を有効にすると Bluetooth が落ちる**: ホワイトリスト外の機器で `OplusBassClientService` が null になり、`com.android.bluetooth` がクラッシュします。`connect` は BASS を必ず禁止にしてから接続します。
- **音量を上げてもほとんど変わらない**: Sparxie は値が変わらない VCP 命令に Volume State 通知を返さず、ColorOS のスタックはその操作を永久に待ち続けます（ログに `OperationMonitorTimeoutFired` が繰り返し出る）。以後の音量変更がイヤホンに届かず、イヤホン側の音量が低いまま固定されます。モジュールはイヤホン側の音量を `hw_volume` に設定してから VCP を無効にすることで回避しています。
- **左右が別グループになる**: CSIS の登録順によっては、同じ SIRK なのに左右が別グループとして保存され、片耳しか鳴りません。`/data/misc/bluedroid/bt_config.conf` で、2台目の `DeviceGroupBin` と `CsisSetInfoBin` の3バイト目（グループ ID）を1台目に揃えてください。編集するときは Bluetooth をオフにし、`com.android.bluetooth` を `kill -STOP` してから行い、その後プロセスを kill して再起動させます。

## ビルド

```sh
bash tools/build.sh        # bin/leatool.dex を再生成
```

インストール用の zip は、リポジトリ直下のファイル（`META-INF`、`module.prop`、`customize.sh`、`service.sh`、`action.sh`、`leatool.sh`、`hw_volume`、`bin/`）をまとめて作成します。
