#!/bin/sh
# -*- mode: shell-script; indent-tabs-mode: nil; sh-basic-offset: 4; -*-
# ex: ts=8 sw=4 sts=4 et filetype=sh
#
# Persistência do live (entrada "com persistência" do menu de boot):
#   rd.overlay=LABEL=VOIDBR_PERSIST
# Se a partição com esse nome ainda não existe, cria no espaço livre depois
# da ISO, formata em ext4 e prepara as pastas que o dmsquash-live procura
# (LiveOS/overlay-<nome da ISO>-<UUID da ISO> e LiveOS/ovlwork).
#
# Só ACRESCENTA uma partição no fim: nunca mexe nas que já existem. Não faz
# nada em CD/DVD, em mídia somente leitura, sem espaço livre (mínimo 256 MiB)
# ou sem lugar na tabela de partições -- aí o live segue sem persistência.
#
# Chamado pela regra do udev de voidbr-persist-genrules.sh, com o caminho do
# dispositivo da ISO, ANTES do dmsquash-live-root (nome da tarefa
# 01voidbr-persist na fila do initqueue).

command -v getarg >/dev/null || . /lib/dracut-lib.sh
command -v get_rd_overlay >/dev/null || . /lib/overlayfs-lib.sh

MINIMO_MIB=256

pular() {
    info "voidbr-persist: $*"
    exit 0
}

overlay=$(get_rd_overlay) || exit 0
case "$overlay" in
LABEL=*) ;;
*) exit 0 ;;
esac
rotulo=${overlay#LABEL=}
rotulo=${rotulo%%:*}
[ -n "$rotulo" ] || exit 0
[ -n "$1" ] || exit 0

# já existe: o dmsquash-live usa
[ -b "/dev/disk/by-label/$rotulo" ] && exit 0
blkid -t LABEL="$rotulo" >/dev/null 2>&1 && exit 0

# disco onde está a ISO (a ISO pode aparecer como o disco inteiro ou como partição)
iso=$(readlink -f "$1")
nome=${iso##*/}
sys=/sys/class/block/$nome
[ -d "$sys" ] || pular "dispositivo $iso não encontrado"
if [ -f "$sys/partition" ]; then
    disco=$(readlink -f "$sys/..")
    disco=${disco##*/}
else
    disco=$nome
fi
dev=/dev/$disco
case "$disco" in
sr* | loop* | ram* | zram*) pular "mídia sem persistência ($disco)" ;;
esac
[ "$(cat /sys/class/block/$disco/ro 2>/dev/null)" = 0 ] || pular "$dev é somente leitura"

tabela=$(blkid -p -o value -s PTTYPE "$dev" 2>/dev/null)
[ "$tabela" = dos ] || pular "tabela de partições '$tabela' em $dev: só dos (MBR) é suportada"

# fim do que já está ocupado: a ISO e todas as partições
setores=$(blockdev --getsz "$dev") || pular "não leu o tamanho de $dev"
fim=0
iso_setores=$(isosize -d 512 "$iso" 2>/dev/null) && fim=$iso_setores
usadas=0
for p in /sys/class/block/$disco/$disco*; do
    [ -f "$p/partition" ] || continue
    inicio=$(cat "$p/start")
    tamanho=$(cat "$p/size")
    [ $((inicio + tamanho)) -gt $fim ] && fim=$((inicio + tamanho))
    usadas=$((usadas + 1))
done
# a tabela MBR também pode ter entradas que o kernel ignora (tipo 0): conta pelo sfdisk
entradas=$(sfdisk -d "$dev" 2>/dev/null | grep -c 'start=')
[ "$entradas" -gt "$usadas" ] && usadas=$entradas
[ "$usadas" -lt 4 ] || pular "sem lugar na tabela de partições de $dev"
fim_entradas=$(sfdisk -d "$dev" 2>/dev/null | sed -n 's/.*start= *\([0-9]*\), size= *\([0-9]*\).*/\1 \2/p' |
    while read -r s t; do echo $((s + t)); done | sort -n | tail -1)
[ -n "$fim_entradas" ] && [ "$fim_entradas" -gt "$fim" ] && fim=$fim_entradas

# começa alinhado em 1 MiB (2048 setores) depois de tudo
inicio=$(((fim + 2047) / 2048 * 2048))
livre=$((setores - inicio))
[ $livre -ge $((MINIMO_MIB * 2048)) ] || pular "pouco espaço livre em $dev ($((livre / 2048)) MiB)"

info "voidbr-persist: criando a partição $rotulo em $dev ($((livre / 2048)) MiB livres)"
echo "start=$inicio, type=83" | sfdisk --append --no-reread --no-tell-kernel -q "$dev" >/dev/null 2>&1 ||
    pular "sfdisk não conseguiu acrescentar a partição em $dev"
numero=$(sfdisk -d "$dev" 2>/dev/null | grep -c 'start=')

# avisa o kernel só da partição nova (o disco está em uso: não dá para reler tudo)
partx -a --nr "$numero" "$dev" 2>/dev/null || addpart "$dev" "$numero" "$inicio" "$livre" 2>/dev/null
udevadm settle --timeout=10 2>/dev/null
parte=""
for p in /sys/class/block/$disco/$disco*; do
    [ "$(cat "$p/partition" 2>/dev/null)" = "$numero" ] && parte=/dev/${p##*/}
done
[ -b "$parte" ] || pular "o kernel não viu a partição nova $numero de $dev"

mkfs.ext4 -q -F -L "$rotulo" "$parte" || pular "mkfs.ext4 falhou em $parte"

# pastas que o dmsquash-live procura (rd.live.dir, padrão LiveOS)
dir=$(getarg rd.live.dir)
[ -n "$dir" ] || dir=LiveOS
iso_rotulo=$(blkid -s LABEL -o value "$iso")
iso_uuid=$(blkid -s UUID -o value "$iso")
mkdir -p /run/initramfs/voidbr-persist
if mount -t ext4 "$parte" /run/initramfs/voidbr-persist; then
    mkdir -p "/run/initramfs/voidbr-persist/$dir/ovlwork" \
        "/run/initramfs/voidbr-persist/$dir/overlay-$iso_rotulo-$iso_uuid"
    umount /run/initramfs/voidbr-persist
fi
rmdir /run/initramfs/voidbr-persist 2>/dev/null
udevadm settle --timeout=10 2>/dev/null
info "voidbr-persist: partição $parte ($rotulo) pronta"
exit 0
