#!/bin/bash
sudo systemctl stop NetworkManager
sudo hostnamectl set-hostname gw.corp.test

# Obter IP por DHCP na interface eth0 externa (WAN)
sudo ip link set eth0 up
sudo dhcpcd eth0

sudo ifconfig eth1 10.0.1.1 netmask 255.255.255.0 up
sudo ifconfig eth2 10.0.3.1 netmask 255.255.255.0 up
sudo ifconfig eth3 10.0.2.1 netmask 255.255.255.0 up

# Ativar routing entre as sub-redes
sudo sysctl -w net.ipv4.ip_forward=1

ip -br a