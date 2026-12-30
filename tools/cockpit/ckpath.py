"""Paths of the cockpit generator. Temporary files go to $CK_WORK (default /tmp/f35-cockpit)."""
import os
REPO=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..'))+'/'
WORK=os.environ.get('CK_WORK','/tmp/f35-cockpit').rstrip('/')+'/'
ORIG=os.path.join(os.path.dirname(os.path.abspath(__file__)),'orig/Models/')   # source geometry: tub, seat, pedals, PCD bezels, standby screen
SCR=(.360,-.105,.165)      # panoramic display: half width, bottom, top (m); 8:3 like the picture. The keys below it are spread by the same factor.
KEYS=SCR[0]/.300
os.makedirs(WORK+'dec',exist_ok=True)
