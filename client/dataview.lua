-- DataView: чтение и запись байтовых структур для нативов RedM.
-- Библиотека общая для нескольких ресурсов, поэтому её держат одинаковой везде
-- и правят только здесь, а копии синхронизируют.
--
-- Создание буфера:
--   DataView.ArrayBuffer(длина) -- новый нулевой буфер;
--   DataView.Wrap(строка)       -- обёртка над готовыми байтами;
--   view:SubView(начало)        -- вид на тот же буфер с другого места;
--                               здесь начало считается от единицы, а не от нуля.
-- Натив получает байты через view:Buffer(), размер -- через view:ByteLength().
--
-- Доступ к полям: view:SetUint32(смещение, значение) и парный view:GetUint32(
-- смещение); так же Int8/Uint8/Int16/Uint16/Int32/Int64/Uint64/Float32/Float64
-- и LuaInt/UluaInt/LuaNum. Смещения указываются в байтах и считаются от нуля.
-- Последний аргумент true переключает порядок байт на big-endian, по умолчанию
-- little-endian.
--
-- Строки: view:SetFixedString(смещение, длина, текст) для поля фиксированной
-- длины и view:SetString(смещение, текст) для текста с нулём в конце; читаются
-- через GetFixedString и GetString. Есть такие же FixedInt и FixedUint для
-- целых нестандартной ширины.
--
-- Границы буфера библиотека не нарушает: значение, которое не влезает, не
-- записывается (сеттер просто возвращает сам вид), а чтение за границей даёт
-- nil. Ошибку при этом никто не бросает, поэтому размер структуры нужно
-- задавать правильно сразу.
--
-- DataView.BigInt(текст) переводит десятичную строку в 64-битное число. Эта же
-- функция по историческим причинам объявлена глобально (BigInt).
--
-- Когда string.blob недоступен (офлайн-тесты вне игры), новый буфер занимает
-- не меньше 41 байта: столько требуют нативы, возвращающие текст. Первая же
-- запись приводит длину байтовой строки к запрошенной.
local _strblob = string.blob or function(length)
    return string.rep("\0", math.max(41, length))
end

DataView = {
    EndBig = ">",
    EndLittle = "<",
    Types = {
        Int8 = { code = "i1", size = 1 },
        Uint8 = { code = "I1", size = 1 },
        Int16 = { code = "i2", size = 2 },
        Uint16 = { code = "I2", size = 2 },
        Int32 = { code = "i4", size = 4 },
        Uint32 = { code = "I4", size = 4 },
        Int64 = { code = "i8", size = 8 },
        Uint64 = { code = "I8", size = 8 },
        LuaInt = { code = "j", size = 8 },
        UluaInt = { code = "J", size = 8 },
        LuaNum = { code = "n", size = 8 },
        Float32 = { code = "f", size = 4 },
        Float64 = { code = "d", size = 8 },
        String = { code = "z", size = -1 },
    },
    FixedTypes = {
        String = { code = "c", size = -1 },
        Int = { code = "i", size = -1 },
        Uint = { code = "I", size = -1 },
    },
}
DataView.__index = DataView

local function _ib(o, l, t)
    return ((t.size < 0 and true) or (o + (t.size - 1) <= l))
end

local function _ef(big)
    return (big and DataView.EndBig) or DataView.EndLittle
end

local SetFixed = nil

function DataView.ArrayBuffer(length)
    return setmetatable({
        offset = 1,
        length = length,
        blob = _strblob(length)
    }, DataView)
end

function DataView.Wrap(blob)
    return setmetatable({
        offset = 1,
        blob = blob,
        length = blob:len(),
    }, DataView)
end

function DataView:Buffer()
    return self.blob
end

function DataView:ByteLength()
    return self.length
end

function DataView:ByteOffset()
    return self.offset
end

function DataView:SubView(offset)
    return setmetatable({
        offset = offset,
        blob = self.blob,
        length = self.length,
    }, DataView)
end

for label, datatype in pairs(DataView.Types) do
    DataView["Get" .. label] = function(self, offset, endian)
        local o = self.offset + offset
        if _ib(o, self.length, datatype) then
            local v, _ = string.unpack(_ef(endian) .. datatype.code, self.blob, o)
            return v
        end
        return nil
    end

    DataView["Set" .. label] = function(self, offset, value, endian)
        local o = self.offset + offset
        if _ib(o, self.length, datatype) then
            return SetFixed(self, o, value, _ef(endian) .. datatype.code)
        end
        return self
    end

    if datatype.size >= 0 and string.packsize(datatype.code) ~= datatype.size then
        local msg = "Pack size of %s (%d) does not match cached length: (%d)"
        error(msg:format(label, string.packsize(datatype.code), datatype.size))
        return nil
    end
end

for label, datatype in pairs(DataView.FixedTypes) do
    DataView["GetFixed" .. label] = function(self, offset, typelen, endian)
        local o = self.offset + offset
        if o + (typelen - 1) <= self.length then
            local code = _ef(endian) .. "c" .. tostring(typelen)
            local v, _ = string.unpack(code, self.blob, o)
            return v
        end
        return nil
    end

    DataView["SetFixed" .. label] = function(self, offset, typelen, value, endian)
        local o = self.offset + offset
        if o + (typelen - 1) <= self.length then
            local code = _ef(endian) .. "c" .. tostring(typelen)
            return SetFixed(self, o, value, code)
        end
        return self
    end
end

SetFixed = function(self, offset, value, code)
    local fmt = {}
    local values = {}

    if self.offset < offset then
        local size = offset - self.offset
        fmt[#fmt + 1] = "c" .. tostring(size)
        values[#values + 1] = self.blob:sub(self.offset, offset - 1)
    end

    fmt[#fmt + 1] = code
    values[#values + 1] = value

    -- У форматов переменной длины (например "z") packsize не работает, поэтому
    -- размер записи берём по фактически упакованному значению.
    local known, ps = pcall(string.packsize, fmt[#fmt])
    if not known then ps = #string.pack(fmt[#fmt], value) end

    -- Значение, которое не влезает целиком, не пишем: иначе буфер молча вырос
    -- бы и перестал совпадать с размером структуры натива.
    if (offset + ps - 1) > self.length then return self end

    if (offset + ps) <= self.length then
        local newoff = offset + ps
        local size = self.length - newoff + 1
        fmt[#fmt + 1] = "c" .. tostring(size)
        values[#values + 1] = self.blob:sub(newoff, self.length)
    end

    self.blob = string.pack(table.concat(fmt, ""), table.unpack(values))
    self.length = self.blob:len()
    return self
end

function BigInt(text)
    local string1 = DataView.ArrayBuffer(16)
    string1:SetInt64(0, text)
    return string1:GetInt64(0)
end

DataView.BigInt = BigInt