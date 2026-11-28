#!/system/bin/sh
C="/data/app/~~4_Wdb_gMBvmjakbeKSyKqA==/com.qiuyu.ksu-VNXHc9noVrEi3JJsaWNz4A==/lib/arm64/libksud.so late-load --kmi android16-6.12 --allow-shell --package-name com.qiuyu.ksu 2>&1; echo LATE_LOAD_RC=\$?"
sleep 1
i=0
while [ $i -lt 25 ]; do
  echo "$C"
  sleep 1.5
  i=$((i+1))
done
