#!/bin/bash
sudo systemctl stop NetworkManager
sudo hostnamectl set-hostname gw.corp.test

# IP fixo na interface eth0 externa (WAN / Bridge)
sudo ip addr flush dev eth0
sudo ip addr add 192.168.1.247/24 dev eth0
sudo ip link set eth0 up
sudo ip route replace default via 192.168.1.1 dev eth0

# Interfaces das sub-redes internas
sudo ifconfig eth1 10.0.1.1 netmask 255.255.255.0 up
sudo ifconfig eth2 10.0.3.1 netmask 255.255.255.0 up
sudo ifconfig eth3 10.0.2.1 netmask 255.255.255.0 up

# Ativar routing entre as sub-redes
sudo sysctl -w net.ipv4.ip_forward=1

ip -br a