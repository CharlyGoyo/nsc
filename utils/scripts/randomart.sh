#!/bin/bash

art=$(ls pages/articulos/ | shuf -n1)
firefox https://nscristiandad.es/articulos/${art%.*}
