#!/bin/bash

GW_IP="192.168.1.247"
CLIENT_IP="192.168.1.232/24"

sudo systemctl stop NetworkManager
sudo hostnamectl set-hostname client.corp.test

# Garantir interface ativa com IP fixo na rede Bridge
sudo ip addr flush dev eth0
sudo ip addr add "$CLIENT_IP" dev eth0
sudo ip link set eth0 up
sudo ip route replace default via 192.168.1.1 dev eth0

# Rotas para as redes públicas/serviços da Enterprise através da Gateway
sudo ip route replace 10.0.1.0/24 via "$GW_IP" dev eth0
sudo ip route replace 10.0.2.0/24 via "$GW_IP" dev eth0

ip -br a
ip route