function measure_pellet_sides(imageFolder, outputFolder)
% Estimate thickness from the original, tray-adjacent side photographs.
repository = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1 || isempty(imageFolder)
    imageFolder = fullfile(repository,'examples','images');
end
if nargin < 2 || isempty(outputFolder)
    outputFolder = fullfile(repository,'results');
end
if ~isfolder(outputFolder)
    [created,message] = mkdir(outputFolder);
    assert(created,'Could not create output folder: %s',message);
end
files = compose("pellet_side_%02d.jpg",1:7);
offset = [290 305 323 349 343 315 336];
trayX = [50 200 400 650 900 1150 1399];
trayY = [
    56 58 64 68 72 76 79
    65 66 67 69 71 71 71
    62 62 62 62 63 62 62
    61 62 67 73 78 82 85
    58 60 65 72 78 81 84
    59 58 57 57 57 56 55
    66 64 64 66 67 68 70
];
centers = {
    [222 273 316 362 408 452 520 566 617 658 730 818 864 957 1033 1079 1125 1169 1212 1288]
    [188 279 340 386 431 479 520 580 614 656 693 723 752 782 825 864 905 958 1002 1085 1125 1165 1212 1257 1320]
    [41 103 145 185 231 275 316 383 423 463 508 571 620 666 703 740 778 822 866 913 949 990 1034 1075 1110 1147 1199 1249 1298]
    [195 242 282 320 355 397 439 481 524 562 602 630 685 737 778 832 880 924 971 1018 1081 1124 1168 1208 1278 1327]
    [157 200 259 299 340 380 425 463 533 565 598 638 675 711 753 791 833 899 952 993 1031 1065 1105 1152 1220]
    [230 273 344 386 429 474 517 560 605 652 686 716 757 800 841 880 931 972 1011 1044 1074 1100 1141 1185 1228 1268 1308 1348]
    [274 361 445 501 552 598 660 800 870 917 985 1050 1098 1180 1224 1267 1314 1358 1396]
};
faceOn = {[2], [1 4 5 6 7 14 15 21], [2 3 4 5 6 8 9], ...
    [1 8 10 12 13], [1 6 9], [20], [14]};
overlap = {[], [], [], [11], [], [19 21], []};
clipped = {[], [], [], [], [], [], [19]};

% Long ruler ticks at 10 through 120 mm. The nearest dark stroke is refined
% at the top of the ruler and the local slope is measured over 30 mm.
rulerX = [
    199 291 382 473 563 653 742 831 920 1010 1099 1190
    170 258 346 434 521 608 695 781 869 957 1044 1133
    176 265 352 439 527 614 701 787 874 962 1048 1136
    181 273 364 455 545 635 724 813 903 994 1085 1177
    178 265 350 435 520 605 688 772 856 941 1025 1110
    178 270 361 453 545 635 726 815 906 997 1089 1181
    213 316 417 518 618 717 816 916 1016 1117 1219 1323
];
photoIds = find(isfile(fullfile(imageFolder,files)));
assert(~isempty(photoIds),'No supported pellet_side photographs in %s.',imageFolder);
raw = table();
n = numel(photoIds);
calibration = nan(n,5);
guide = figure('Color','white','Visible','off','Position',[55 55 1540 1060]);
cleanupGuide = onCleanup(@() close(guide));
page = tiledlayout(guide,n,1,'TileSpacing','compact','Padding','compact');
for row = 1:n
    i = photoIds(row);
    I = imread(fullfile(imageFolder,files(i)),'AutoOrient',true);
    if i == 1
        I = rot90(I,2);
    elseif i == 6
        I = rot90(I,1);
    end
    sx = size(I,2)/1400;
    sy = size(I,1)/1050;
    J = imresize(I,[1050 1400]);
    tick = findTicks(J,rulerX(i,:));
    t = 10:10:120;
    scaleFit = polyfit(t,tick*sx,1);
    slope = (tick(4:end)-tick(1:end-3))*sx/30;
    mids = (tick(4:end)+tick(1:end-3))*sx/2;
    edgeFit = polyfit(trayX,trayY(i,:),2);
    [scaleY, peaks] = matVerticalScale(J,i,scaleFit(1)/sy);
    scaleY = scaleY*sy;
    if peaks == 0
        warning('PelletAnalysis:VerticalCalibrationFallback', ...
            'Photo %s: mat grid could not be calibrated. Using the ruler scale for both axes.', ...
            files(i));
    end
    calibration(row,:) = [scaleFit(1) min(slope) max(slope) scaleY peaks];

    base = round(offset(i)*sy);
    cropRows = base+(1:round(110*sy));
    assert(~isempty(cropRows) && cropRows(1)>0 && cropRows(end)<=size(I,1), ...
        'PelletAnalysis:InvalidCrop','Pellet row crop is outside photo %s.',files(i));
    roi = I(cropRows,:,:);
    red = imgaussfilt(double(roi(:,:,1)),1);
    green = imgaussfilt(double(roi(:,:,2)),1);
    edge = polyval(edgeFit,(1:size(roi,2))/sx)*sy;
    xSeed = round(centers{i}*sx);
    m = numel(xSeed);
    reasons = repmat("measured",m,1);
    reasons(faceOn{i}) = "face_visible";
    reasons(overlap{i}) = "overlap";
    reasons(clipped{i}) = "image_edge";
    [measurements,boundaries,seed,status] = segmentRow(red,green,edge,xSeed,mids,slope,scaleY,[sx sy],135,0);
    for j=1:m
        if reasons(j)=="measured" && status(j)~="ok"
            reasons(j) = status(j);
        end
    end
    kept = reasons=="measured";
    if ~any(kept)
        warning('PelletAnalysis:NoMeasurements', ...
            'Photo %s: no candidate yielded a usable measurement.',files(i));
    end
    % Include the nominal thickness and vary one setting at a time.
    % A missing or rejected contour makes the sensitivity range unavailable.
    alternateSettings = [125 0; 145 0; 135 -1; 135 1];
    scenarioThickness = [measurements(:,1) NaN(m,size(alternateSettings,1))];
    for k = 1:size(alternateSettings,1)
        [scenario,~,~,scenarioStatus] = segmentRow(red,green,edge,xSeed,mids,slope,scaleY,[sx sy], ...
            alternateSettings(k,1),alternateSettings(k,2));
        validScenario = kept & scenarioStatus=="ok";
        scenarioThickness(validScenario,k+1) = scenario(validScenario,1);
    end
    sensitivity = max(scenarioThickness,[],2,'includemissing') - ...
        min(scenarioThickness,[],2,'includemissing');
    measurements(~kept,:) = NaN;
    sensitivity(~kept) = NaN;
    raw = [raw; table(repmat(files(i),m,1),(1:m)',reasons,seed(:,1),seed(:,2)+base, ...
        measurements(:,1),measurements(:,2),measurements(:,3),sensitivity, ...
        'VariableNames',{'Photo','Pellet_ID','Status','Oriented_X_px','Oriented_Y_px', ...
        'Thickness_mm','MaximumWidth_mm','ProjectedArea_mm2','SensitivityRange_mm'})]; %#ok<AGROW>
    ax = nexttile(page);
    imshow(roi,'Parent',ax);
    hold(ax,'on');
    for j = 1:m
        color = [.12 .98 .55];
        if ~kept(j)
            color = [1 .62 .23];
        end
        if ~isempty(boundaries{j})
            b = boundaries{j};
            plot(ax,b(:,2),b(:,1),'-','Color',color,'LineWidth',1);
        end
        x = xSeed(j);
        text(ax,x,100*sy,string(j),'FontSize',7,'HorizontalAlignment','center', ...
            'Color',color,'FontWeight','bold','BackgroundColor',[.16 .18 .18],'Margin',.5);
    end
    title(ax,sprintf('%s   |   %d measured / %d visible',strrep(files(i),'_','\_'),sum(kept),m), ...
        'FontSize',10);
    fprintf('%s scale (x / y) %.3f / %.3f, grid intervals %d, retained %d of %d\n', ...
        files(i),scaleFit(1),scaleY,peaks,sum(kept),m);
    fprintf('ticks: %s\n',mat2str(tick));
end
title(page,'Pellet side views | green: measured, orange: excluded');
output = 'pellet_side_thickness';
writetable(raw,fullfile(outputFolder,output+"_measurements.csv"));
photo = [reshape(files(photoIds),[],1); "Pooled appearances"];
observed = zeros(n+1,1);
accepted = observed;
results = NaN(n+1,9);
for i=1:n+1
    rows = true(height(raw),1);
    if i<=n
        rows = raw.Photo==photo(i);
    end
    observed(i) = nnz(rows);
    v = raw.Thickness_mm(rows & raw.Status=="measured");
    accepted(i)=numel(v);
    if ~isempty(v)
        q = prctile(v,[25 50 75]);
        dv = raw.SensitivityRange_mm(rows & raw.Status=="measured");
        results(i,:) = [mean(v),std(v),min(v),q,max(v),median(dv,'omitnan'),max(dv,[],'omitnan')];
    end
end
summary = [table(photo,observed,accepted,'VariableNames',{'Photo','Visible','Measured'}), ...
    array2table(results,'VariableNames',{'Mean_mm','SampleSD_mm','Min_mm','Q1_mm', ...
    'Median_mm','Q3_mm','Max_mm','MedianSensitivity_mm','MaxSensitivity_mm'}), ...
    array2table([calibration; NaN(1,size(calibration,2))],'VariableNames',{'Ruler_px_per_mm', ...
    'MinLocalRuler_px_per_mm','MaxLocalRuler_px_per_mm','Vertical_px_per_mm','GridIntervals'})];
writetable(summary,fullfile(outputFolder,output+"_statistics.csv"));
disp(summary);
disp(groupsummary(raw,"Status"));
exportgraphics(guide,fullfile(outputFolder,output+"_overlay.png"),'Resolution',150);

fig = figure('Color','white','Visible','off','Position',[60 60 1120 450]);
cleanupFig = onCleanup(@() close(fig));
tiles = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(tiles);
valid = raw.Status=="measured";
histogram(ax,raw.Thickness_mm(valid),'BinWidth',.15,'FaceColor',[.05 .44 .48],'EdgeColor','white');
if any(valid)
    xline(ax,results(end,5),'k--','Median');
end
xlabel(ax,'Projected thickness (mm)'); ylabel(ax,'Appearances');
title(ax,sprintf('Pooled distribution (n = %d)',accepted(end)));
grid(ax,'on');
ax = nexttile(tiles);
hold(ax,'on');
for i=1:n
    values = raw.Thickness_mm(valid & raw.Photo==files(photoIds(i)));
    if ~isempty(values)
        scatter(ax,repmat(i,numel(values),1),values,18,[.18 .53 .58],'filled','MarkerFaceAlpha',.38);
        plot(ax,i,median(values),'dk','MarkerFaceColor','k','MarkerSize',5);
    end
end
xticks(ax,1:n); xticklabels(ax,compose('%02d',photoIds));
xlim(ax,[.6 n+.4]); xlabel(ax,'Side photo'); ylabel(ax,'Projected thickness (mm)');
title(ax,'Individual measurements and photo medians'); grid(ax,'on');
exportgraphics(fig,fullfile(outputFolder,output+"_distribution.png"),'Resolution',150);
end

function ticks = findTicks(J, approximate)
gray = double(rgb2gray(J));
ticks = zeros(size(approximate));
for j=1:numel(approximate)
    p = approximate(j);
    probe = mean(gray(65:168,p+(-12:12)),2);
    onset = find(movmean(probe,3)>125,1);
    assert(~isempty(onset),'Ruler upper edge could not be found.');
    y = 64+onset;
    x = p+(-6:6);
    levels = mean(gray(y+(32:42),x),1);
    [~,k] = min(levels);
    ticks(j) = x(k);
end
assert(all(diff(ticks)>70 & diff(ticks)<112),'Check the assigned 10 mm ruler ticks.');
end

function [scale, intervals] = matVerticalScale(J, i, reference)
% Square mat grid beside the tray is the independent cross-check for the
% vertical scale. Fit a periodic sequence of strong horizontal grid lines.
windows = [20 70; 12 63; 4 29; 5 30; 10 37; 8 68; 13 75];
last = [408 401 430 444 431 309 443];
cols=windows(i,1):windows(i,2);
y=1:last(i);
red=double(J(y,cols,1));
green=double(J(y,cols,2));
v=movmean(median(green-red,2),3);
[pks,idx]=findpeaks(v,'MinPeakDistance',24,'MinPeakProminence',8);
p=10*reference;
bestScore=-Inf;
best=[];
for k=1:numel(idx)
    for d=linspace(.94*p,1.06*p,90)
        phase=(idx-idx(k))/d;
        matches=abs(phase-round(phase))<.048;
        if nnz(matches)<3
            continue
        end
        score=sum(min(pks(matches),100))-4*sum(abs(phase(matches)-round(phase(matches))));
        if score>bestScore
            bestScore=score;
            best=[round(phase(matches)) idx(matches)];
        end
    end
end
intervals=0;
scale=reference;
if ~isempty(best)
    fitCoefficients=polyfit(best(:,1),best(:,2),1);
    residual=best(:,2)-polyval(fitCoefficients,best(:,1));
    if max(abs(residual))<4
        scale=fitCoefficients(1)/10;
        intervals=size(best,1)-1;
    end
end
end

function [M,B,S,status] = segmentRow(red,green,edge,xSeed,mids,slope,scaleY,pixelScale,threshold,shift)
[h,w]=size(red);
s = pixelScale(1);
sy = pixelScale(2);
foreground=(red>threshold & red-green>-13) & ((1:h)' <= edge+shift*sy);
foreground=imclose(foreground,strel('disk',2));
foreground=foreground & ((1:h)' <= edge+shift*sy);
foreground=bwareaopen(foreground,160);
holes=imfill(foreground,'holes') & ~foreground;
foreground=foreground | (holes & ~bwareaopen(holes,80));
D=bwdist(~foreground);
seeds=false(h,w);
m=numel(xSeed);
S=nan(m,2);
status=repmat("unclear_contour",m,1);
for j=1:m
    x=xSeed(j);
    cols=max(1,x-round(5*s)):min(w,x+round(5*s));
    rows=max(1,floor(edge(x)-46*sy)):min(h,floor(edge(x)+shift*sy));
    v=D(rows,cols);
    [val,k]=max(v(:));
    if val>5*s
        [row,col]=ind2sub(size(v),k);
        S(j,:)=[cols(col) rows(row)];
        seeds(rows(row),cols(col))=true;
    end
end
L=watershed(imimposemin(-D,seeds | ~foreground));
L(~foreground)=0;
B=cell(m,1);
M=nan(m,3);
angles=0:179;
directions=[cosd(angles);sind(angles)];
for j=1:m
    if isnan(S(j,1))
        continue
    end
    id=L(S(j,2),S(j,1));
    if id==0
        continue
    end
    win=max(1,xSeed(j)-round(47*s)):min(w,xSeed(j)+round(47*s));
    mask=L(:,win)==id;
    components=bwconncomp(mask,8);
    if components.NumObjects~=1
        continue
    end
    region=regionprops(components,'ConvexHull','Area');
    if region.Area<400 || any(mask(:,[1,end]),'all')
        continue
    end
    outline=bwboundaries(mask,8,'noholes');
    B{j}=outline{1}+[0 win(1)-1];
    sx=interp1(mids,slope,min(max(xSeed(j),min(mids)),max(mids)),'linear');
    p=(region.ConvexHull./[sx scaleY])*directions;
    width=max(p,[],1)-min(p,[],1);
    M(j,:)=[min(width) max(width) region.Area/(sx*scaleY)];
    if M(j,2) > 6.8
        status(j)="suspected_merge";
    else
        status(j)="ok";
    end
end
end
