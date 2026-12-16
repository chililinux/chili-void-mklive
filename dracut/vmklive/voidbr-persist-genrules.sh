#!/bin/sh
# -*- mode: shell-script; indent-tabs-mode: nil; sh-basic-offset: 4; -*-
# ex: ts=8 sw=4 sts=4 et filetype=sh
#
# Regra do udev que chama o voidbr-persist quando o dispositivo da ISO
# aparece. O nome da tarefa (01voidbr-persist) a põe na fila do initqueue
# antes da dmsquash-live-root, que monta o live e procura a persistência.

command -v getarg >/dev/null || . /lib/dracut-lib.sh

case "$root" in
live:/dev/*)
    {
        printf 'KERNEL=="%s", RUN+="/sbin/initqueue --settled --onetime --unique --name 01voidbr-persist /sbin/voidbr-persist %s"\n' \
            "${root#live:/dev/}" "${root#live:}"
        printf 'SYMLINK=="%s", RUN+="/sbin/initqueue --settled --onetime --unique --name 01voidbr-persist /sbin/voidbr-persist %s"\n' \
            "${root#live:/dev/}" "${root#live:}"
    } >>/etc/udev/rules.d/95-voidbr-persist.rules
    ;;
esac
