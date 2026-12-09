/**
 * Worker thread body for text extraction (see material-text.js): reads one stored
 * file, extracts and chunks its text and posts `{ status, chunks, error }` back.
 * Runs with a memory limit and is terminated on timeout, so a hostile file can
 * neither exhaust the server's memory nor block its event loop.
 */
import fs from 'node:fs/promises';
import { parentPort, workerData } from 'node:worker_threads';
import { chunkUnits, extractDocumentText } from './text-extract.js';

const { filePath, fileType } = workerData;
const buffer = await fs.readFile(filePath);
const { status, units, error } = await extractDocumentText(buffer, fileType);
parentPort.postMessage({ status, chunks: status === 'ready' ? chunkUnits(units) : [], error });
