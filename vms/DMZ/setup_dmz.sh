#!/bin/bash
sudo systemctl stop NetworkManager
sudo hostnamectl set-hostname dns.corp.test

sudo ifconfig eth1 10.0.1.10 netmask 255.255.255.0 up
sudo route add -net 10.0.0.0/16 gw 10.0.1.1
sudo ip route replace default via 10.0.1.1 dev eth1