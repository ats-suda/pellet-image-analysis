function tests = tPelletMeasurements
% Verify the bundled photographs and side-view calibration edge cases.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repository = fileparts(fileparts(mfilename('fullpath')));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(repository,'src')));
testCase.TestData.images = fullfile(repository,'examples','images');
testCase.TestData.reference = fullfile(repository,'examples','outputs');
end

function setup(testCase)
folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
testCase.TestData.work = folder.Folder;
end

function testBundledMeasurementsMatchExamples(testCase)
data = testCase.TestData;
resultFolder = fullfile(data.work,'results');
measure_pellet_top_01(fullfile(data.images,'pellet_top_01.jpg'),resultFolder);
measure_pellet_sides(data.images,resultFolder);
measure_pellet_edges(data.images,resultFolder);

prefixes = ["pellet_top_01","pellet_side_thickness","pellet_edge_thickness"];
for prefix = prefixes
    for suffix = ["_measurements.csv","_statistics.csv"]
        name = prefix + suffix;
        actual = readtable(fullfile(resultFolder,name),'TextType','string');
        reference = readtable(fullfile(data.reference,name),'TextType','string');
        verifyReferenceTable(testCase,actual,reference);
    end
    for suffix = ["_overlay.png","_distribution.png"]
        info = imfinfo(fullfile(resultFolder,prefix+suffix));
        verifyEqual(testCase,string(info.Format),"png");
    end
end
end

function testVerticalResizePreservesRevisedSideMeasurements(testCase)
data = testCase.TestData;
name = 'pellet_edge_01.jpg';
original = imread(fullfile(data.images,name),'AutoOrient',true);
factor = 1.04;
changedHeight = round(size(original,1)*factor);
stretched = imresize(original,[changedHeight size(original,2)]);
inputFolder = writeVariant(data.work,name,stretched);
resultFolder = fullfile(data.work,'results');
measure_pellet_edges(inputFolder,resultFolder);

file = 'pellet_edge_thickness_statistics.csv';
actual = readtable(fullfile(resultFolder,file));
reference = readtable(fullfile(data.reference,file));
verifyEqual(testCase,actual.Measured(1),reference.Measured(1));
verifyGreaterThan(testCase,actual.GridIntervals(1),0);
verifyEqual(testCase,actual.Vertical_px_per_mm(1)/reference.Vertical_px_per_mm(1), ...
    changedHeight/size(original,1),'AbsTol',.015);
verifyEqual(testCase,actual.Mean_mm(1),reference.Mean_mm(1),'AbsTol',.03);
end

function testWarnsWhenVerticalGridIsMissing(testCase)
data = testCase.TestData;
name = 'pellet_side_01.jpg';
image = rot90(imread(fullfile(data.images,name),'AutoOrient',true),2);
scaleX = size(image,2)/1400;
scaleY = size(image,1)/1050;
image(1:round(408*scaleY),round(20*scaleX):round(70*scaleX),:) = 0;
inputFolder = writeVariant(data.work,name,rot90(image,2));
resultFolder = fullfile(data.work,'results');

verifyWarning(testCase,@() measure_pellet_sides(inputFolder,resultFolder), ...
    'PelletAnalysis:VerticalCalibrationFallback');
summary = readtable(fullfile(resultFolder,'pellet_side_thickness_statistics.csv'));
verifyEqual(testCase,summary.GridIntervals(1),0);
verifyEqual(testCase,summary.Ruler_px_per_mm(1),summary.Vertical_px_per_mm(1),'AbsTol',1e-10);
verifyGreaterThan(testCase,summary.Measured(1),0);
end

function testWarnsWhenNoCandidateIsMeasurable(testCase)
data = testCase.TestData;
name = 'pellet_side_01.jpg';
image = rot90(imread(fullfile(data.images,name),'AutoOrient',true),2);
scaleX = size(image,2)/1400;
scaleY = size(image,1)/1050;
image(round(291*scaleY):round(394*scaleY),round(185*scaleX):end,:) = 0;
inputFolder = writeVariant(data.work,name,rot90(image,2));
resultFolder = fullfile(data.work,'results');

verifyWarning(testCase,@() measure_pellet_sides(inputFolder,resultFolder), ...
    'PelletAnalysis:NoMeasurements');
summary = readtable(fullfile(resultFolder,'pellet_side_thickness_statistics.csv'));
verifyEqual(testCase,summary.Measured(1),0);
verifyTrue(testCase,isnan(summary.Mean_mm(1)));
verifyTrue(testCase,isfile(fullfile(resultFolder,'pellet_side_thickness_distribution.png')));
end

function inputFolder = writeVariant(work,name,image)
inputFolder = fullfile(work,'input');
mkdir(inputFolder);
imwrite(image,fullfile(inputFolder,name),'Quality',100);
end

function verifyReferenceTable(testCase,actual,reference)
assertEqual(testCase,actual.Properties.VariableNames,reference.Properties.VariableNames);
assertEqual(testCase,height(actual),height(reference));
for column = 1:width(actual)
    values = actual{:,column};
    expected = reference{:,column};
    if isnumeric(expected)
        finite = isfinite(expected);
        verifyEqual(testCase,isfinite(values),finite);
        verifyEqual(testCase,isnan(values),isnan(expected));
        verifyEqual(testCase,values(finite),expected(finite),'AbsTol',1e-9);
    else
        verifyEqual(testCase,values,expected);
    end
end
end
