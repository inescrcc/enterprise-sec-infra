#!/bin/bash
sudo systemctl stop NetworkManager
sudo hostnamectl set-hostname business.corp.test

sudo ifconfig eth1 10.0.2.10 netmask 255.255.255.0 up
sudo ip route replace default via 10.0.2.1