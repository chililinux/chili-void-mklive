#!/bin/sh
# -*- mode: shell-script; indent-tabs-mode: nil; sh-basic-offset: 4; -*-
# ex: ts=8 sw=4 sts=4 et filetype=sh
#
# Aplica idioma, teclado e fuso do live a partir da linha de boot:
#   locale.LANG=<locale>     (ex: en_US.UTF-8)   padrão: pt_BR.UTF-8
#   vconsole.keymap=<keymap> (ex: us)            padrão: br-abnt2
#   vconsole.font=<fonte>                        padrão: ter-v20n
# O fuso vem do idioma: pt_BR -> America/Sao_Paulo, demais -> UTC.

type getarg >/dev/null 2>&1 || . /lib/dracut-lib.sh

LOCALE=$(getarg locale.LANG)
[ -z "$LOCALE" ] && LOCALE="pt_BR.UTF-8"

KEYMAP=$(getarg vconsole.keymap)
[ -z "$KEYMAP" ] && KEYMAP="br-abnt2"

case "$LOCALE" in
pt_BR*) TIMEZONE="America/Sao_Paulo" ;;
*)      TIMEZONE="UTC" ;;
esac

# also enable this locale in newroot.
echo "LANG=$LOCALE" >$NEWROOT/etc/locale.conf
echo "LANGUAGE=${LOCALE%%.*}" >>$NEWROOT/etc/locale.conf
echo "LC_COLLATE=C" >>$NEWROOT/etc/locale.conf
echo "LC_ALL=$LOCALE" >>$NEWROOT/etc/locale.conf

# set keymap too.
# Com o voidbr-keyboard (pacote voidbr-utils) grava no rc.conf o KEYMAP e o
# teclado gráfico equivalente (XKB_LAYOUT, XKB_MODEL, XKB_VARIANT, XKB_OPTIONS),
# que os ambientes gráficos do VoidBR leem. Sem ele, grava só o KEYMAP.
if [ -f ${NEWROOT}/etc/vconsole.conf ]; then
	sed -e "s,^KEYMAP=.*,KEYMAP=$KEYMAP," -i $NEWROOT/etc/vconsole.conf
elif [ -f ${NEWROOT}/etc/rc.conf ]; then
	if [ -x ${NEWROOT}/usr/local/bin/voidbr-keyboard ]; then
		chroot ${NEWROOT} /usr/local/bin/voidbr-keyboard --quiet "$KEYMAP"
	else
		sed -e "s,^#\?KEYMAP=.*,KEYMAP=$KEYMAP," -i $NEWROOT/etc/rc.conf
	fi
fi

sed -e "s|#\?en_US.UTF-8 UTF-8|#en_US.UTF-8 UTF-8|g" -i $NEWROOT/etc/default/libc-locales
sed -e "/$LOCALE UTF-8/s/^\#//" -i $NEWROOT/etc/default/libc-locales

sed -i -e "s|#\?TIMEZONE=.*|TIMEZONE=$TIMEZONE|g" $NEWROOT/etc/rc.conf
ln -sf "/usr/share/zoneinfo/$TIMEZONE" $NEWROOT/etc/localtime

#font
FONT=$(getarg vconsole.font)
[ -z "$FONT" ] && FONT="ter-v20n"
sed -i -e "s|#\?FONT=.*|FONT=$FONT|g" $NEWROOT/etc/rc.conf

# só gera o locale se ele ainda não veio pronto na ISO (evita atrasar o boot)
_loc="${LOCALE%%.*}"
if ! chroot ${NEWROOT} locale -a 2>/dev/null | grep -qi "^${_loc}\.utf-\?8$"; then
	chroot ${NEWROOT} sh -c "xbps-reconfigure -f glibc-locales"
fi
