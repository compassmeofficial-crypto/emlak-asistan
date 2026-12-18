#!/bin/sh
# Dart testlerindeki beklenen değerleri bağımsız Python hesabıyla yeniden üretir.
cd "$(dirname "$0")" || exit 1
python3 expected.py > beklenen_degerler.log && python3 bank_expected.py > emsal_banki_ve_csv.log && echo "Günlükler yazıldı."
