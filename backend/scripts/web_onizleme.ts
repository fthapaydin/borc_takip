// Derlenmiş web uygulamasını yerelde gösterir: cd app && flutter build web --debug
import path from 'node:path';
import express from 'express';

const folder = path.resolve(import.meta.dirname, '../../app/build/web');
express().use(express.static(folder)).listen(4180, '127.0.0.1', () => console.log('Web önizleme: http://localhost:4180'));
