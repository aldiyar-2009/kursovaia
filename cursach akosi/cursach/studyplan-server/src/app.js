require('dotenv').config();
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const routes = require('./routes');
const { notFound, errorHandler } = require('./middleware/errorHandler');

const app = express();
app.use(helmet());
app.use(cors());
app.use(express.json({ limit: '5mb' })); // файлы не передаются — только метаданные записей
app.use('/api', routes);
app.use(notFound);
app.use(errorHandler);

module.exports = app;
