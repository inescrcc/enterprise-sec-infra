#!/bin/bash

GW_IP="192.168.1.247"

sudo hostnamectl set-hostname client.corp.test

# Garantir interface ativa e com IP por DHCP (via dhcpcd se NetworkManager estiver parado)
sudo ip link set eth0 up
if ! ip -4 addr show eth0 | grep -q "192.168."; then
    sudo systemctl stop NetworkManager 2>/dev/null
    sudo dhcpcd eth0
fi

# Rotas para as redes públicas/serviços da Enterprise através da Gateway
sudo ip route replace 10.0.1.0/24 via "$GW_IP" dev eth0
sudo ip route replace 10.0.2.0/24 via "$GW_IP" dev eth0

ip -br a
ip route